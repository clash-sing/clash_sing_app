import 'dart:convert';
import 'dart:io' show Directory;

import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:drift/native.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_path_provider.dart';

typedef Json = Map<String, dynamic>;

/// 原生 sing-box 订阅不经过模板，写什么样的都有。这里每条是一种会装不上、连不上或不出声地直连的写法，
/// 三个平台用同一张表。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late Directory tmpDir;
  late ProfileRepository profiles;
  late AppendRuleRepository rules;

  setUp(() async {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    tmpDir = await Directory.systemTemp.createTemp('native_subscription_test');
    mockPathProviderChannel(tmpDir.path);
    db = AppDatabase(NativeDatabase.memory());
    profiles = ProfileRepository(db: db, pathOf: testProfilePathOf(tmpDir.path));
    rules = AppendRuleRepository(db: db);
    await profiles.ready;
    await rules.ready;
    sl.registerSingleton<ProfileRepository>(profiles);
    sl.registerSingleton<AppendRuleRepository>(rules);
  });

  tearDown(() async {
    MergeSingboxConfig.debugKernelRunsAsService = null;
    MergeSingboxConfig.debugSupportsProcessRules = null;
    sl.reset();
    await db.close();
    await tmpDir.delete(recursive: true);
  });

  /// 写得齐全的一份，下面各条在它上面改。
  Json subscription() => jsonDecode(jsonEncode({
    'dns': {
      'servers': [
        {'type': 'local', 'tag': 'local'},
      ],
    },
    'inbounds': [
      {'type': 'tun', 'tag': 'tun-in', 'address': ['172.19.0.1/30', 'fdfe:dcba:9876::1/126'], 'auto_route': true},
      {'type': 'mixed', 'tag': 'mixed-in', 'listen': '127.0.0.1', 'listen_port': 2080},
    ],
    'outbounds': [
      {'type': 'selector', 'tag': 'main', 'outbounds': ['node-a', 'node-b', 'direct']},
      {'type': 'socks', 'tag': 'node-a', 'server': 'example.com', 'server_port': 1080},
      {'type': 'socks', 'tag': 'node-b', 'server': 'example.com', 'server_port': 1081},
      {'type': 'direct', 'tag': 'direct'},
    ],
    'route': {
      'auto_detect_interface': true,
      'final': 'main',
      'rules': [
        {'action': 'sniff'},
      ],
    },
  })) as Json;

  Future<int> add(Json config) => profiles.addProfile(
    entry: ProfileEntry(id: 0, userOrder: 0, name: '示例订阅', url: 'https://example.com'),
    configJson: jsonEncode(config),
  );

  Future<Json> merge(int id) async {
    await profiles.selectProfile(id);
    await MergeSingboxConfig.merge();
    return jsonDecode(await (await CoreStorage().getUsingConfig()).readAsString()) as Json;
  }

  Json? inbound(Json config, String tag) =>
      (config['inbounds'] as List).cast<Json>().where((i) => i['tag'] == tag).firstOrNull;
  Json tun(Json config) => (config['inbounds'] as List).cast<Json>().firstWhere((i) => i['type'] == 'tun');
  Json outbound(Json config, String tag) =>
      (config['outbounds'] as List).cast<Json>().firstWhere((o) => o['tag'] == tag);
  Json route(Json config) => config['route'] as Json;
  Json cache(Json config) => ((config['experimental'] as Json)['cache_file'] as Json?) ?? const {};
  List<Json> routeRules(Json config) => (route(config)['rules'] as List).cast<Json>();

  // 内核由系统服务启动的平台上，订阅的入站换成 App 自己的
  for (final (platform, service) in [('Windows', true), ('安卓', false), ('macOS', false)]) {
    group(platform, () {
      setUp(() {
        MergeSingboxConfig.debugKernelRunsAsService = service;
        MergeSingboxConfig.debugSupportsProcessRules = platform != 'macOS';
      });

      /// 一条：订阅在哪里不一样，生效的配置应该怎样。
      void check(String name, void Function(Json config) edit, void Function(Json merged) expected) =>
          test(name, () async {
            final config = subscription();
            edit(config);
            expected(await merge(await add(config)));
          });

      check('写得齐全的：入站、路由、DNS 都照订阅写的', (_) {}, (merged) {
        expect(tun(merged)['auto_route'], isTrue);
        expect(route(merged)['final'], 'main');
        expect(routeRules(merged).where((r) => r['action'] == 'sniff'), hasLength(1));
        expect((merged['dns'] as Json)['strategy'], isNull);
        expect((merged['dns'] as Json)['servers'], hasLength(1));
        expect(outbound(merged, 'main')['default'], isNull);
      });

      check('socks、http 入站带内核已经不认的旧字段：去掉，入站留着', (config) {
        (config['inbounds'] as List).addAll([
          {'type': 'socks', 'tag': 'socks-in', 'listen': '::', 'listen_port': 2081, 'sniff': true, 'domain_strategy': 'ipv4_only'},
          {
            'type': 'http', 'tag': 'http-in', 'listen': '127.0.0.1', 'listen_port': 2082, //
            'sniff_override_destination': true, 'sniff_timeout': '1s', 'udp_disable_domain_unmapping': true,
          },
        ]);
      }, (merged) {
        if (service) {
          expect(inbound(merged, 'socks-in') ?? inbound(merged, 'http-in'), isNull);
        } else {
          expect(inbound(merged, 'socks-in'), {'type': 'socks', 'tag': 'socks-in', 'listen': '::', 'listen_port': 2081});
          expect(inbound(merged, 'http-in'), {'type': 'http', 'tag': 'http-in', 'listen': '127.0.0.1', 'listen_port': 2082});
        }
      });

      check('入站要内核去改系统代理：不让它改（App 没有这个权限，内核会启动失败）；监听地址不动', (config) {
        (config['inbounds'] as List).cast<Json>()[1]
          ..['set_system_proxy'] = true
          ..['listen'] = '0.0.0.0';
        (config['inbounds'] as List).add(
          {'type': 'http', 'tag': 'http-in', 'listen': '127.0.0.1', 'listen_port': 2082, 'set_system_proxy': true},
        );
      }, (merged) {
        expect(jsonEncode(merged), isNot(contains('set_system_proxy')));
        // 局域网共享只在内核用 App 权限运行的平台上照订阅写的
        expect(inbound(merged, 'mixed-in')!['listen'], service ? '127.0.0.1' : '0.0.0.0');
      });

      check('两个 mixed 入站：App 的端口只给第一个，不会抢同一个端口', (config) {
        (config['inbounds'] as List).add({'type': 'mixed', 'tag': 'mixed-2', 'listen': '127.0.0.1', 'listen_port': 2082});
      }, (merged) {
        expect(inbound(merged, 'mixed-in')!['listen_port'], CsSettingsStorage().mixedPort);
        expect(inbound(merged, 'mixed-2')?['listen_port'], service ? isNull : 2082);
      });

      for (final path in ['/etc/sing-box/cache.db', r'C:\sing-box\cache.db']) {
        check('缓存和日志写了绝对路径 $path：用 App 自己的位置', (config) {
          config['experimental'] = {'cache_file': {'enabled': true, 'path': path}};
          config['log'] = {'level': 'info', 'output': path};
        }, (merged) {
          expect(cache(merged)['enabled'], isTrue);
          expect(cache(merged)['path'], isNull);
          expect((merged['log'] as Json?)?['output'], isNull);
        });
      }

      check('自带 tun，没写 auto_detect_interface：补上，不然连节点的流量绕回 tun', (config) {
        route(config).remove('auto_detect_interface');
      }, (merged) => expect(route(merged)['auto_detect_interface'], isTrue));

      check('写了 auto_detect_interface 为 false、指定了网卡的：不动', (config) {
        route(config)
          ..['auto_detect_interface'] = false
          ..['default_interface'] = 'eth0';
      }, (merged) => expect(route(merged)['auto_detect_interface'], isFalse));

      check('自带 tun，没写 auto_route：补上，不然流量不进 tun', (config) {
        tun(config).remove('auto_route');
      }, (merged) => expect(tun(merged)['auto_route'], isTrue));

      check('没有识别域名的规则：补在最前面，不然按域名的规则都不命中', (config) {
        route(config)['rules'] = [
          {'domain_suffix': ['example.com'], 'action': 'route', 'outbound': 'main'},
        ];
      }, (merged) {
        expect(routeRules(merged).first, {'action': 'sniff'});
        expect(routeRules(merged).last['domain_suffix'], ['example.com']);
      });

      check('没写 route.final、第一个出站是直连：没命中规则的流量走主页显示的那个分组', (config) {
        route(config).remove('final');
        final outbounds = config['outbounds'] as List;
        outbounds.insert(0, outbounds.removeLast());
      }, (merged) => expect(route(merged)['final'], 'main'));

      check('没写 route.final，也没有分组：照内核的规矩用第一个出站', (config) {
        route(config).remove('final');
        (config['outbounds'] as List).removeAt(0);
      }, (merged) => expect(route(merged)['final'], isNull));

      group('主分组第一位是直连', () {
        void directFirst(Json config, {String? defaultMember}) {
          outbound(config, 'main')
            ..['outbounds'] = ['direct', 'auto', 'node-a']
            ..addAll({'default': ?defaultMember});
          (config['outbounds'] as List).addAll([
            {'type': 'urltest', 'tag': 'auto', 'outbounds': ['node-a', 'node-b']},
            {'type': 'selector', 'tag': 'cn-sites', 'outbounds': ['direct', 'main']},
          ]);
        }

        check('没选过、订阅没写默认：用第一个走代理的；别的分组有意排第一位的不动', directFirst, (merged) {
          expect(outbound(merged, 'main')['default'], 'auto');
          expect(outbound(merged, 'cn-sites')['default'], isNull);
        });

        check('订阅写明默认是直连：不动', (config) => directFirst(config, defaultMember: 'direct'), (merged) {
          expect(outbound(merged, 'main')['default'], 'direct');
        });

        test('选过的照选的', () async {
          final config = subscription();
          directFirst(config);
          final id = await add(config);
          SettingsStorage().rememberSelectedOutbounds(id, {'main': 'node-a'});
          expect(outbound(await merge(id), 'main')['default'], 'node-a');
        });

        // 界面上选不了直连。旧版本连着时升级，旧内核还在用直连，打开 App 就把它记下了
        test('记着的是直连：不当成选过，再连接时走代理；别的分组记着的直连照旧', () async {
          final config = subscription();
          directFirst(config);
          outbound(config, 'cn-sites')['outbounds'] = ['main', 'direct'];
          final id = await add(config);
          await merge(id);
          SettingsStorage().rememberSelectedOutbounds(id, {'main': 'direct', 'cn-sites': 'direct'});
          final merged = await merge(id);
          expect(outbound(merged, 'main')['default'], 'auto');
          expect(outbound(merged, 'cn-sites')['default'], 'direct');
        });

        for (final defaultMember in ['node-a', 'direct']) {
          test('记着的是直连，订阅写明了默认成员：照订阅写的 $defaultMember', () async {
            final config = subscription();
            directFirst(config, defaultMember: defaultMember);
            final id = await add(config);
            SettingsStorage().rememberSelectedOutbounds(id, {'main': 'direct'});
            expect(outbound(await merge(id), 'main')['default'], defaultMember);
          });
        }

        // 旧版本的界面选不了直连，只会是断开再连以后被内核换过去的
        test('从旧版本升级，主页记着的是直连：不当成选过', () async {
          final config = subscription();
          directFirst(config);
          final id = await add(config);
          SettingsStorage().rememberLast(profileId: id, node: 'direct', group: 'main');
          expect(outbound(await merge(id), 'main')['default'], 'auto');
        });
      });

      group('用户的「直连」规则', () {
        Future<Json> withRule(void Function(Json config) edit) async {
          final config = subscription();
          edit(config);
          final id = await add(config);
          await rules.add(profileId: id, target: 'direct', ruleType: 'domain', value: 'rule.example');
          return merge(id);
        }

        String targetOf(Json merged) =>
            routeRules(merged).firstWhere((r) => (r['domain'] as List?)?.contains('rule.example') ?? false)['outbound']
                as String;

        test('订阅的直连出站叫别的名字：指向它', () async {
          final merged = await withRule((config) {
            outbound(config, 'direct')['tag'] = '直连';
            outbound(config, 'main')['outbounds'] = ['node-a', 'node-b', '直连'];
          });
          expect(targetOf(merged), '直连');
        });

        test('订阅没有直连出站：加一个，默认出站不变', () async {
          final merged = await withRule((config) {
            (config['outbounds'] as List).removeLast();
            outbound(config, 'main')['outbounds'] = ['node-a', 'node-b'];
          });
          expect(outbound(merged, targetOf(merged))['type'], 'direct');
          expect(route(merged)['final'], 'main');
          expect((merged['outbounds'] as List).first['tag'], 'main');
        });
      });

      check('有两个 DNS、没写查节点地址用哪个', (config) {
        (config['dns'] as Json)['servers'] = [
          {'type': 'https', 'tag': 'far', 'server': '192.0.2.1', 'detour': 'main'},
          {'type': 'udp', 'tag': 'near', 'server': '192.0.2.2'},
        ];
      }, (merged) {
        // 只有 Windows 的内核为此拒绝启动；别的平台照订阅的规则查，不改
        final resolver = route(merged)['default_domain_resolver'];
        if (!service) return expect(resolver, isNull);
        final server = ((merged['dns'] as Json)['servers'] as List).cast<Json>().firstWhere((s) => s['tag'] == resolver);
        expect(server['type'], 'local');
      });

      check('tun 让系统把流量发到本地代理端口：跟着 App 的端口走；写了别的端口的不动', (config) {
        final proxy = {'enabled': true, 'server': '127.0.0.1', 'server_port': 2080};
        tun(config)['platform'] = {'http_proxy': proxy};
      }, (merged) {
        final proxy = (tun(merged)['platform'] as Json?)?['http_proxy'] as Json?;
        if (proxy?['enabled'] == true) expect(proxy!['server_port'], CsSettingsStorage().mixedPort);
        expect(service || proxy != null, isTrue);
      });

      group('tun 只写了 IPv4 地址', () {
        void v4(Json config) => tun(config)['address'] = ['172.19.0.1/30'];

        // Windows 上 tun 用 App 的取值，带 IPv6：网站的 IPv6 地址交给没有 IPv6 的节点会打不开
        for (final strategy in [null, 'prefer_ipv4', 'prefer_ipv6']) {
          check('DNS 的 strategy 是 $strategy', (config) {
            v4(config);
            (config['dns'] as Json).addAll({'strategy': ?strategy});
          }, (merged) {
            expect((merged['dns'] as Json)['strategy'], service ? 'ipv4_only' : strategy);
            // 只有 IPv6 地址的节点还能连
            final resolver = route(merged)['default_domain_resolver'];
            expect(resolver, service ? {'server': 'local', 'strategy': 'prefer_ipv4'} : isNull);
            expect(tun(merged)['address'], ['172.19.0.1/30', if (service) 'fdfe:dcba:9876::1/126']);
          });
        }

        check('订阅写明只要 IPv6 的：不动', (config) {
          v4(config);
          (config['dns'] as Json)['strategy'] = 'ipv6_only';
        }, (merged) => expect((merged['dns'] as Json)['strategy'], 'ipv6_only'));

        check('用虚拟地址的：域名交给节点，不用改', (config) {
          v4(config);
          ((config['dns'] as Json)['servers'] as List).add({'type': 'fakeip', 'tag': 'fake', 'inet4_range': '198.18.0.0/15'});
        }, (merged) => expect((merged['dns'] as Json)['strategy'], isNull));

        test('查节点地址用的 DNS 是订阅写的那个，订阅写的取法不盖掉', () async {
          if (!service) return;
          final config = subscription();
          v4(config);
          route(config)['default_domain_resolver'] = 'local';
          expect(route(await merge(await add(config)))['default_domain_resolver'], {'server': 'local', 'strategy': 'prefer_ipv4'});
          route(config)['default_domain_resolver'] = {'server': 'local', 'strategy': 'ipv6_only'};
          expect(route(await merge(await add(config)))['default_domain_resolver'], {'server': 'local', 'strategy': 'ipv6_only'});
        });
      });

      check('分组的 default 写成空的：等于没写，主分组不落到直连', (config) {
        outbound(config, 'main')
          ..['outbounds'] = ['direct', 'node-a']
          ..['default'] = '';
      }, (merged) => expect(outbound(merged, 'main')['default'], 'node-a'));

      check('没写 route.final，第一个出站是节点、第一个分组写明了默认直连：没命中规则的流量照旧走节点', (config) {
        outbound(config, 'main')['default'] = 'direct';
        final outbounds = config['outbounds'] as List;
        outbounds.insert(0, outbounds.removeAt(1));
        route(config).remove('final');
      }, (merged) {
        expect((merged['outbounds'] as List).first['tag'], 'node-a');
        expect(route(merged)['final'], isNull);
      });

      check('没写 route.final，第一个出站是 block、第一个分组写明了默认直连：没命中规则的流量照旧拒绝，不改走直连', (config) {
        outbound(config, 'main')['default'] = 'direct';
        (config['outbounds'] as List).insert(0, {'type': 'block', 'tag': 'block'});
        route(config).remove('final');
      }, (merged) {
        expect((merged['outbounds'] as List).first['type'], 'block');
        expect(route(merged)['final'], isNull);
      });

      for (final (first, member) in [('block', 'node-a'), ('node-a', 'node-b'), ('direct', 'direct')]) {
        check('没写 route.final，第一个出站是 $first、第一个分组默认是 $member：用第一个分组', (config) {
          outbound(config, 'main')['default'] = member;
          final outbounds = config['outbounds'] as List;
          if (first == 'block') outbounds.add({'type': 'block', 'tag': 'block'});
          outbounds.insert(0, outbounds.removeAt(outbounds.indexWhere((o) => o['tag'] == first)));
          route(config).remove('final');
        }, (merged) {
          expect((merged['outbounds'] as List).first['tag'], first);
          expect(route(merged)['final'], 'main');
        });
      }

      for (final member in ['node-a', 'direct']) {
        check('没写 route.final，第一个出站就是第一个分组、默认是 $member：用的还是它', (config) {
          outbound(config, 'main')['default'] = member;
          route(config).remove('final');
        }, (merged) {
          expect(route(merged)['final'] ?? (merged['outbounds'] as List).first['tag'], 'main');
          expect(outbound(merged, 'main')['default'], member);
        });
      }

      group('tun 导入后没有地址：补上 IPv4 的，不然隧道建不起来', () {
        for (final (name, address) in [
          ('老写法，只有 inet4_address', {'inet4_address': '172.19.0.1/30'}),
          ('老写法，inet4_address 和 inet6_address 都有', {
            'inet4_address': '172.19.0.1/30',
            'inet6_address': ['fdfe:dcba:9876::1/126'],
          }),
          ('address 是空列表', {'address': <String>[]}),
        ]) {
          /// 存下的订阅：导入时先读进插件的模型再写出。
          Json imported() {
            final config = subscription();
            tun(config)
              ..remove('address')
              ..addAll(address);
            return jsonDecode(jsonEncode(SingBox.fromJson(config).toJson())) as Json;
          }

          void expectUsable(Json merged) {
            expect(tun(merged)['address'], ['172.19.0.1/30', if (service) 'fdfe:dcba:9876::1/126'], reason: 'tun 要有地址');
            // Windows 上 tun 带 IPv6，不知道订阅原来有没有：按没有的处理
            expect((merged['dns'] as Json)['strategy'], service ? 'ipv4_only' : isNull, reason: '网站只查 IPv4 地址');
            expect(route(merged)['default_domain_resolver'], service ? {'server': 'local', 'strategy': 'prefer_ipv4'} : isNull);
          }

          test('$name：连接时', () async => expectUsable(await merge(await add(imported()))));

          test('$name：导入检查时', () async {
            final checked = (await MergeSingboxConfig.kernelInput())!(imported());
            expectUsable(jsonDecode(jsonEncode(checked)) as Json);
          });
        }

        test('系统代理模式不用 tun，DNS 不改', () async {
          if (!service) return;
          CsSettingsStorage().proxyMode = ProxyMode.systemProxy;
          addTearDown(() => CsSettingsStorage().proxyMode = ProxyMode.tun);
          final config = subscription();
          tun(config).remove('address');
          expect(((await merge(await add(config)))['dns'] as Json)['strategy'], isNull);
        });
      });

      check('tun 只写了 IPv6 地址：不动', (config) {
        tun(config)['address'] = ['fdfe:dcba:9876::1/126'];
      }, (merged) {
        expect(tun(merged)['address'], [if (service) '172.19.0.1/30', 'fdfe:dcba:9876::1/126']);
        expect((merged['dns'] as Json)['strategy'], isNull);
      });

      group('带 WireGuard（endpoint）的订阅：Windows 的内核服务用不了它', () {
        void wireguard(Json config, {required List<String> main, String? main_}) {
          config['endpoints'] = [
            {'type': 'wireguard', 'tag': 'wg'},
          ];
          outbound(config, 'main')
            ..['outbounds'] = main
            ..['default'] = main_;
        }

        check('分组里还有别的节点：去掉它，改用别的节点，不落到直连', (config) {
          wireguard(config, main: ['wg', 'direct', 'node-a'], main_: 'wg');
        }, (merged) {
          expect(outbound(merged, 'main')['outbounds'], service ? ['direct', 'node-a'] : ['wg', 'direct', 'node-a']);
          expect(outbound(merged, 'main')['default'], service ? 'node-a' : 'wg');
        });

        check('分组里没有别的节点：留着它的位置，宁可连不上也不改走直连', (config) {
          wireguard(config, main: ['wg', 'direct']);
        }, (merged) {
          expect(outbound(merged, 'main')['outbounds'], ['wg', 'direct']);
          expect(outbound(merged, 'main')['default'], isNull);
        });

        test('选着它、分组里还有别的节点：去掉它，改用别的节点', () async {
          final config = subscription();
          wireguard(config, main: ['wg', 'direct', 'node-a']);
          final id = await add(config);
          SettingsStorage().rememberSelectedOutbounds(id, {'main': 'wg'});
          final merged = await merge(id);
          expect(outbound(merged, 'main')['outbounds'], service ? ['direct', 'node-a'] : ['wg', 'direct', 'node-a']);
          expect(outbound(merged, 'main')['default'], service ? 'node-a' : 'wg');
        });

        test('分组里只剩一个选着直连的分组：留着它的位置，不改走直连', () async {
          final config = subscription();
          wireguard(config, main: ['wg', 'child'], main_: 'wg');
          (config['outbounds'] as List).add(
            {'type': 'selector', 'tag': 'child', 'outbounds': ['node-a', 'direct'], 'default': 'node-a'},
          );
          final id = await add(config);
          SettingsStorage().rememberSelectedOutbounds(id, {'main': 'wg', 'child': 'direct'});
          final merged = await merge(id);
          expect(outbound(merged, 'child')['default'], 'direct');
          expect(outbound(merged, 'main')['outbounds'], ['wg', 'child'], reason: '去掉 wg 以后只能走直连');
          expect(outbound(merged, 'main')['default'], 'wg');
        });

        for (final (name, selected) in [
          ('没选过', const <String, String>{}),
          ('选过的节点没了', {'main': 'node-gone'}),
        ]) {
          test('子分组去掉它以后才走代理、主分组$name：主分组改用子分组，不走直连', () async {
            final config = subscription();
            wireguard(config, main: ['direct', 'child']);
            (config['outbounds'] as List).add({'type': 'selector', 'tag': 'child', 'outbounds': ['wg', 'node-a']});
            final id = await add(config);
            if (selected.isNotEmpty) SettingsStorage().rememberSelectedOutbounds(id, selected);
            final merged = await merge(id);
            expect(outbound(merged, 'child')['default'], service ? 'node-a' : isNull);
            expect(outbound(merged, 'main')['default'], 'child');
          });
        }

        test('主分组用着它、子分组选过的节点没了：子分组先换成走代理的，主分组改用子分组', () async {
          final config = subscription();
          wireguard(config, main: ['wg', 'child'], main_: 'wg');
          (config['outbounds'] as List).add({'type': 'selector', 'tag': 'child', 'outbounds': ['direct', 'node-a']});
          final id = await add(config);
          SettingsStorage().rememberSelectedOutbounds(id, {'child': 'node-gone'});
          final merged = await merge(id);
          expect(outbound(merged, 'child')['default'], 'node-a');
          expect(outbound(merged, 'main')['outbounds'], service ? ['child'] : ['wg', 'child']);
          expect(outbound(merged, 'main')['default'], service ? 'child' : 'wg');
        });

        test('主分组没选过、第一个是子分组，子分组去掉它以后走代理：主分组还用子分组，不换别的节点', () async {
          final config = subscription();
          wireguard(config, main: ['child', 'node-a']);
          (config['outbounds'] as List).add({'type': 'selector', 'tag': 'child', 'outbounds': ['wg', 'node-a']});
          final merged = await merge(await add(config));
          expect(outbound(merged, 'child')['default'], service ? 'node-a' : isNull);
          expect(outbound(merged, 'main')['default'], isNull, reason: '第一个成员就是子分组');
        });

        test('隔着两层分组：最里层去掉它、中间一层换成走代理的以后，主分组也不再用它', () async {
          final config = subscription();
          wireguard(config, main: ['wg', 'middle'], main_: 'wg');
          (config['outbounds'] as List).addAll([
            {'type': 'selector', 'tag': 'middle', 'outbounds': ['direct', 'leaf']},
            {'type': 'selector', 'tag': 'leaf', 'outbounds': ['wg', 'node-a']},
          ]);
          final id = await add(config);
          SettingsStorage().rememberSelectedOutbounds(id, {'middle': 'node-gone'});
          final merged = await merge(id);
          expect(outbound(merged, 'middle')['default'], 'leaf');
          expect(outbound(merged, 'main')['default'], service ? 'middle' : 'wg');
        });

        test('导入检查用的配置也去掉它', () async {
          final config = subscription();
          wireguard(config, main: ['wg', 'direct', 'node-a'], main_: 'wg');
          final checked = jsonDecode(jsonEncode((await MergeSingboxConfig.kernelInput())!(config))) as Json;
          expect(outbound(checked, 'main')['outbounds'], service ? ['direct', 'node-a'] : ['wg', 'direct', 'node-a']);
          expect(outbound(checked, 'main')['default'], service ? 'node-a' : 'wg');
        });

        test('导入时算进跳过的节点', () {
          final config = subscription();
          wireguard(config, main: ['wg', 'node-a']);
          final result = SubscriptionFetchResult(
            singBox: SingBox.fromJson(config),
            name: '示例订阅',
            outboundsCount: 2,
            lastUpdated: 0,
            subscribeUrl: 'https://example.com',
            webPageUrl: '',
            isLocalFile: false,
            skippedOutbounds: const [SkippedOutbound(tag: 'bad', type: 'vmess', reason: 'reason')],
          );
          expect(MergeSingboxConfig.skippedNodes(result).map((node) => (node.tag, node.type)), [
            ('bad', 'vmess'),
            if (service) ('wg', 'wireguard'),
          ]);
        });
      });

      group('几个订阅有同名分组：内核按订阅分开记选着的节点', () {
        Json enabled([String? id]) => subscription()
          ..['experimental'] = {'cache_file': {'enabled': true, 'cache_id': ?id}};

        // 旧版本里所有订阅共用一份缓存，各分组选着的节点和出站模式只有它记着
        test('从旧版本升级：已有的订阅都接着用原来的那一份，后加的各用各的', () async {
          final before = [await add(enabled()), await add(enabled('own')), await add(enabled())];
          Future<List<Object?>> written() async => [for (final id in before) cache(await merge(id))['cache_id']];
          expect(await written(), [null, 'own', null], reason: '旧版本记在订阅自己写的名字下面');

          // 常见模板写的都是同一个名字
          final added = [await add(enabled()), await add(enabled('own')), await add(enabled('own'))];
          final ids = [for (final id in added) cache(await merge(id))['cache_id']];
          expect(ids.toSet(), hasLength(3));
          expect(ids, isNot(contains(anyOf(isNull, 'own'))));
          // 切走再切回，还是原来的
          expect(await written(), [null, 'own', null]);
          expect(cache(await merge(added.first))['cache_id'], ids.first);
        });

        test('从旧版本升级：删掉、改名、更新以后，剩下的仍用原来的那一份', () async {
          final [current, other, third] = [await add(enabled()), await add(enabled()), await add(enabled())];
          await merge(current);
          await profiles.deleteProfile(current);
          final renamed = profiles.getProfile(other)!.copyWith(name: '改过的名字');
          await profiles.updateProfile(renamed, configJson: jsonEncode(enabled()));
          for (final id in [other, third]) {
            expect(cache(await merge(id))['cache_id'], isNull);
          }
        });

        for (final (format, data) in [
          (
            'Clash',
            'proxies:\n  - {name: node-a, type: ss, server: example.com, port: 8388, cipher: aes-128-gcm, password: example}\n'
                'proxy-groups:\n  - {name: 选择, type: select, proxies: [node-a, DIRECT]}\nrules: ["MATCH,选择"]\n',
          ),
          (
            'Base64',
            base64Encode(utf8.encode('ss://${base64Encode(utf8.encode('aes-128-gcm:example'))}@example.com:8388#node-a')),
          ),
        ]) {
          test('从旧版本升级：$format 订阅一样，已有的用原来的那一份，后加的分开', () async {
            Future<int> addText() async =>
                add(jsonDecode(jsonEncode((await SingBoxConfigProvider.provide(data)).toJson())) as Json);
            final before = [await addText(), await addText()];
            for (final id in before) {
              expect(cache(await merge(id)), allOf(containsPair('enabled', true), isNot(contains('cache_id'))));
            }
            expect(cache(await merge(await addText()))['cache_id'], isNotNull);
          });
        }

        test('全新安装：每个订阅各用各的', () async {
          await MergeSingboxConfig.merge(); // 第一次打开 App，还没有订阅
          final ids = [
            for (final id in [await add(enabled()), await add(enabled())]) cache(await merge(id))['cache_id'],
          ];
          expect(ids.toSet(), hasLength(2));
          expect(ids, isNot(contains(isNull)));
        });

        test('没写缓存的订阅也分开', () async {
          await merge(await add(enabled()));
          final off = await add(subscription());
          final written = cache(await merge(off));
          expect(written['cache_id'], isNotNull);
          // 安卓和 macOS 的内核不看这一项，总是记着
          if (service) expect(written['enabled'], isTrue);
        });
      });
    });
  }

  group('连接前核对生效的配置：没有这个模式要用的入口时说明原因，不去连', () {
    setUp(() => MergeSingboxConfig.debugKernelRunsAsService = true);
    tearDown(() => CsSettingsStorage().proxyMode = ProxyMode.tun);

    for (final mode in ProxyMode.values) {
      test('合并过的都连得上（${mode.name}）', () async {
        CsSettingsStorage().proxyMode = mode;
        await merge(await add(subscription()));
        expect(await MergeSingboxConfig.missingInbound(), isNull);
      });
    }

    test('生效的还是另一个模式的那一份', () async {
      final file = await CoreStorage().getUsingConfig();
      for (final (mode, written) in [(ProxyMode.tun, 'mixed'), (ProxyMode.systemProxy, 'tun')]) {
        CsSettingsStorage().proxyMode = mode;
        await file.writeAsString('{"inbounds":[{"type":"$written","tag":"in"}]}');
        expect(VpnErrorText.hintOf('${await MergeSingboxConfig.missingInbound()}'), VpnErrorHint.badConfig);
      }
    });

    test('配置正在写，还没写完：看不出来，照常连接', () async {
      await (await CoreStorage().getUsingConfig()).writeAsString('{"inbounds":[');
      expect(await MergeSingboxConfig.missingInbound(), isNull);
    });

    test('上一次合并没有写成功：先重写一次，写好了照常连接', () async {
      final id = await add(subscription());
      await merge(id);
      await (await CoreStorage().getUsingConfig()).writeAsString('{"inbounds":[{"type":"mixed","tag":"in"}]}');
      expect(await MergeSingboxConfig.missingInbound(), isNull);
      expect(await (await CoreStorage().getUsingConfig()).readAsString(), contains('"type":"tun"'));
    });

    test('安卓上没有 tun', () async {
      MergeSingboxConfig.debugKernelRunsAsService = false;
      await (await CoreStorage().getUsingConfig()).writeAsString('{"inbounds":[{"type":"mixed","tag":"mixed-in"}]}');
      expect(await MergeSingboxConfig.missingInbound(), isNotNull);
    });

    test('配置还没写出来：由内核去报', () async {
      expect(await MergeSingboxConfig.missingInbound(), isNull);
    });
  });

  group('安卓通知栏「下一个节点」换的组，和主页的主分组是同一个', () {
    setUp(() => MergeSingboxConfig.debugKernelRunsAsService = false);

    /// 主页按存着的订阅算主分组，通知栏用合并时写下的那一个；流量走的是生效配置的 final。
    Future<void> expectMain(Json config, String expected, {String? finalTag}) async {
      final merged = await merge(await add(config));
      expect(CoreStorage.storage.getString('default_group'), expected);
      expect(SingBox.fromJson(config).defaultGroup, expected);
      expect(route(merged)['final'], finalTag ?? expected);
    }

    const direct = {'type': 'direct', 'tag': 'direct'};
    const auto = {'type': 'urltest', 'tag': 'auto', 'outbounds': ['node-a', 'node-b']};
    const second = {'type': 'selector', 'tag': 'second', 'outbounds': ['node-b', 'node-a']};
    List<Json> nodes(Json config) => (config['outbounds'] as List).cast<Json>().where((o) => o['type'] == 'socks').toList();

    for (final (name, edit, expected) in <(String, void Function(Json), String)>[
      ('写了 final', (c) => (c['outbounds'] as List).insert(0, second), 'main'),
      (
        '没写 final，第一个出站是分组',
        (c) {
          (c['outbounds'] as List).insert(0, second);
          route(c).remove('final');
        },
        'second',
      ),
      (
        '没写 final，第一个出站是直连',
        (c) {
          (c['outbounds'] as List).insert(0, {'type': 'direct', 'tag': 'direct-first'});
          route(c).remove('final');
        },
        'main',
      ),
      (
        '没写 final，第一个出站是节点',
        (c) {
          c['outbounds'] = [...nodes(c), second, direct];
          route(c).remove('final');
        },
        'second',
      ),
      ('final 指向节点', (c) => route(c)['final'] = 'node-b', 'node-b'),
      ('final 指向直连', (c) => route(c)['final'] = 'direct', 'direct'),
      (
        '只有自动选择组，没写 final',
        (c) {
          c['outbounds'] = [auto, ...nodes(c), direct];
          route(c).remove('final');
        },
        'auto',
      ),
    ]) {
      test('原生 sing-box：$name', () async {
        final config = subscription();
        edit(config);
        await expectMain(config, expected);
      });
    }

    const clash = '''
proxies:
  - {name: node-a, type: ss, server: example.com, port: 8388, cipher: aes-128-gcm, password: example}
  - {name: node-b, type: ss, server: example.com, port: 8389, cipher: aes-128-gcm, password: example}
''';
    for (final (name, data, expected) in [
      (
        'Clash，有手动选择组',
        '${clash}proxy-groups:\n'
            '  - {name: 选择, type: select, proxies: [自动, node-a, node-b, DIRECT]}\n'
            '  - {name: 自动, type: url-test, proxies: [node-a, node-b]}\n'
            'rules: ["MATCH,选择"]\n',
        '选择',
      ),
      (
        'Clash，只有自动选择组',
        '${clash}proxy-groups:\n  - {name: 自动, type: url-test, proxies: [node-a, node-b]}\nrules: ["MATCH,自动"]\n',
        'proxy',
      ),
      (
        'Base64',
        base64Encode(utf8.encode([
          for (final name in ['node-a', 'node-b'])
            'ss://${base64Encode(utf8.encode('aes-128-gcm:example'))}@example.com:8388#$name',
        ].join('\n'))),
        'proxy',
      ),
    ]) {
      test(name, () async {
        final config = (await SingBoxConfigProvider.provide(data)).toJson();
        await expectMain(jsonDecode(jsonEncode(config)) as Json, expected);
      });
    }
  });

  // 通知栏换节点只有内核记下，App 的记录可能是旧的。内核先用自己记的，条件是它的那一份不换名字
  test('在通知栏换过、App 还记着旧节点：换订阅、更新内容以后，内核用的还是原来那一份记录', () async {
    MergeSingboxConfig.debugKernelRunsAsService = false;
    await MergeSingboxConfig.merge(); // 全新安装：两个订阅各用各的
    final first = await add(subscription());
    final second = await add(subscription());
    SettingsStorage().rememberSelectedOutbounds(first, {'main': 'node-a'});
    final ids = {for (final id in [first, second]) id: cache(await merge(id))['cache_id']};
    expect(ids[first], isNot(ids[second]));
    for (final id in [first, second, first]) {
      final updated = subscription();
      (updated['outbounds'] as List).add({'type': 'socks', 'tag': 'node-c', 'server': 'example.com', 'server_port': 1082});
      ((updated['outbounds'] as List).first as Json)['outbounds'] = ['node-c', 'node-a', 'node-b', 'direct'];
      await profiles.updateProfile(profiles.getProfile(id)!, configJson: jsonEncode(updated));
      final merged = await merge(id);
      expect(outbound(merged, 'main')['outbounds'], contains('node-c'));
      expect(cache(merged)['cache_id'], ids[id]);
    }
  });

  test('导入检查用的配置和连接时一样补齐：连得上的不会被拦下', () async {
    MergeSingboxConfig.debugKernelRunsAsService = false;
    final config = subscription();
    (config['inbounds'] as List).add({'type': 'socks', 'tag': 'socks-in', 'listen': '::', 'listen_port': 2081, 'sniff': true});
    final checked = (await MergeSingboxConfig.kernelInput())!(config);
    expect(jsonEncode(checked), isNot(contains('"sniff":true')));
  });
}
