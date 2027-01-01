import 'dart:convert';
import 'dart:io' show Directory, File, Platform;
import 'dart:typed_data' show ByteData;

import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/tun_stack.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import '../helpers/fake_path_provider.dart';

// 生成的判别子类构造仅收 tag，其余字段构造后级联赋值
List<Inbound> _sampleInbounds() => [
      TunInbound(tag: 'tun'),
      MixedInbound(tag: 'mixed')
        ..listen = '127.0.0.1'
        ..listenPort = 8890,
    ];

/// merge 全链路 fixture：必填四段齐备 + 一条既有 route 规则 +
/// selector/urltest 分组（match 规则兜底与测速 URL 覆盖均依赖它们）。
const kMergeConfigJson = '{"dns":{},"inbounds":[{"type":"tun","tag":"tun"}],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"urltest","tag":"auto","outbounds":["direct"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],'
    '"route":{"rules":[{"domain":["preexisting.example"],"outbound":"direct"}]}}';

/// 带 sniff 动作的配置：自定义域名规则必须插在嗅探之后才能匹配到域名
/// （TUN 流量在 sniff 前只有目标 IP）。
const kMergeConfigWithSniffJson = '{"dns":{},"inbounds":[{"type":"tun","tag":"tun"}],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],'
    '"route":{"rules":[{"action":"sniff"},'
    '{"domain":["preexisting.example"],"outbound":"direct"}]}}';

/// 带两个 remote 规则集的配置：验证 merge 时给官方规则集注入本地兜底路径。
const kMergeConfigWithRuleSetsJson = '{"dns":{},"inbounds":[{"type":"tun","tag":"tun"}],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],'
    '"route":{"rules":[],"rule_set":['
    '{"tag":"geoip-cn","type":"remote","format":"binary",'
    '"url":"https://testingcf.jsdelivr.net/gh/SagerNet/sing-geoip@rule-set/geoip-cn.srs"},'
    '{"tag":"geosite-cn","type":"remote","format":"binary",'
    '"url":"https://testingcf.jsdelivr.net/gh/SagerNet/sing-geosite@rule-set/geosite-cn.srs"}'
    ']}}';

/// 订阅里带有超出「节点、DNS、路由」范围的字段：未建模的顶层段与出站、入站，
/// 日志文件路径、缓存文件路径、对外监听的入站。合并后这些都应由 App 决定。
const kMergeConfigWithExtraFieldsJson = '{'
    '"log":{"level":"info","output":"extra/box.log"},'
    '"dns":{},'
    '"ntp":{"enabled":true,"server":"time.example.com"},'
    '"certificate":{"store":"system"},'
    '"certificate_providers":[{"type":"acme","tag":"cert-a"}],'
    '"network_namespaces":[{"tag":"ns-a"}],'
    '"http_clients":[{"tag":"default"}],'
    '"endpoints":[{"type":"example-endpoint","tag":"ep-a"}],'
    '"services":[{"type":"example-service","tag":"svc-a"}],'
    '"inbounds":[{"type":"tun","tag":"tun"},'
    '{"type":"mixed","tag":"mixed","listen":"0.0.0.0","listen_port":8890},'
    '{"type":"example-inbound","tag":"in-a","listen":"0.0.0.0","listen_port":1080}],'
    '"outbounds":['
    '{"type":"selector","tag":"proxy","outbounds":["node-a","node-x","direct"],"default":"node-x"},'
    '{"type":"urltest","tag":"auto","outbounds":["node-a","node-x"]},'
    '{"type":"socks","tag":"node-a","server":"example.com","server_port":1080},'
    '{"type":"example-outbound","tag":"node-x","path":"extra/tool"},'
    '{"type":"direct","tag":"direct"}],'
    '"route":{"rules":[]},'
    '"experimental":{"cache_file":{"enabled":true,"path":"extra/cache.db"},'
    '"v2ray_api":{"listen":"0.0.0.0:10085"},'
    '"debug":{"listen":"0.0.0.0:6060"}}'
    '}';

/// 组装一份原生 sing-box JSON 订阅；只给出测试关心的段。
String _subscription({
  List<Map<String, dynamic>> inbounds = const [
    {'type': 'tun', 'tag': 'tun'},
  ],
  required List<Map<String, dynamic>> outbounds,
  List<Object?>? endpoints,
  Map<String, dynamic>? route,
}) =>
    jsonEncode({
      'dns': <String, dynamic>{},
      'inbounds': inbounds,
      'outbounds': outbounds,
      'endpoints': ?endpoints,
      'route': route ?? {'rules': <Object>[]},
    });

/// 按 tag 取合并产物里的出站。
Map<String, dynamic>? _outboundOf(Map<String, dynamic> merged, String tag) =>
    (merged['outbounds'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .where((o) => o['tag'] == tag)
        .firstOrNull;

/// 收集 JSON 里所有对象的键（含嵌套）。
Iterable<String> _allKeys(Object? json) sync* {
  if (json is Map) {
    for (final entry in json.entries) {
      yield entry.key as String;
      yield* _allKeys(entry.value);
    }
  } else if (json is List) {
    for (final item in json) {
      yield* _allKeys(item);
    }
  }
}

/// 在规则集 fixture 基础上可选地给 geoip-cn 预置 initial_path。
String _configWithRuleSets({String? geoipInitialPath}) {
  final config =
      jsonDecode(kMergeConfigWithRuleSetsJson) as Map<String, dynamic>;
  if (geoipInitialPath != null) {
    final ruleSets =
        ((config['route'] as Map<String, dynamic>)['rule_set'] as List<dynamic>);
    (ruleSets.first as Map<String, dynamic>)['initial_path'] = geoipInitialPath;
  }
  return jsonEncode(config);
}

ProfileEntry _entryOf(String name) => ProfileEntry(
      id: 0,
      userOrder: 0,
      name: name,
      url: 'https://example.com/$name',
    );

/// 从合并产物里取 urltest 出站的 url 字段（场景：测速 URL 回退链）。
String? _urltestUrl(Map<String, dynamic> merged) {
  for (final outbound in merged['outbounds'] as List<dynamic>) {
    final map = outbound as Map<String, dynamic>;
    if (map['type'] == OutboundType.urltest) return map['url'] as String?;
  }
  return null;
}

/// 合并结果里的路由规则，不含最前面补上的那条识别域名的。
List<Map<String, dynamic>> _afterSniff(Map<String, dynamic> merged) {
  final rules = ((merged['route'] as Map<String, dynamic>)['rules'] as List).cast<Map<String, dynamic>>();
  expect(rules.first, {'action': 'sniff'});
  return rules.sublist(1);
}

void main() {
  group('applyModeToInbounds', () {
    test('systemProxy 模式移除 tun,端口注入', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.systemProxy, 7890, isDesktop: true,
      );
      expect(result.any((e) => e.type == InboundType.tun), isFalse);
      expect(result.whereType<MixedInbound>().single.listenPort, 7890);
    });

    test('tun 模式保留 tun 并设 interfaceName', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.tun, 8890, isDesktop: true,
      );
      expect(result.whereType<TunInbound>().single.interfaceName, 'Clash-Sing-Tun');
      expect(result.whereType<MixedInbound>().single.listenPort, 8890);
    });

    test('订阅只写了 tun：systemProxy 模式补一个只监听本机的入口，系统代理指向的端口上有人在听', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        [TunInbound(tag: 'tun-in')], ProxyMode.systemProxy, 7890, isDesktop: true,
      );
      expect(result.single.toJson(), {
        'type': 'mixed', 'tag': 'tun-in', 'listen': '127.0.0.1', 'listen_port': 7890, //
      }, reason: '订阅的规则按 tun 的 tag 匹配入站，换了 tag 就都不命中');
    });

    test('订阅没有写入站：systemProxy 模式补的入口 tag 是 mixed-in', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        [], ProxyMode.systemProxy, 7890, isDesktop: true,
      );
      expect(result.single.toJson(), {
        'type': 'mixed', 'tag': 'mixed-in', 'listen': '127.0.0.1', 'listen_port': 7890, //
      });
    });

    test('订阅自己写了 mixed：systemProxy 模式不补入口，tag 不变，有没有 tun 都一样', () {
      for (final hasTun in [true, false]) {
        final result = MergeSingboxConfig.applyModeToInbounds(
          [if (hasTun) TunInbound(tag: 'tun-in'), MixedInbound(tag: 'local')],
          ProxyMode.systemProxy, 7890, isDesktop: true,
        );
        expect(result.single.toJson(), {'type': 'mixed', 'tag': 'local', 'listen_port': 7890});
      }
    });

    test('订阅只写了 tun：tun 模式不多开端口', () {
      for (final isDesktop in [true, false]) {
        final result = MergeSingboxConfig.applyModeToInbounds(
          [TunInbound(tag: 'tun')], ProxyMode.tun, 7890, isDesktop: isDesktop,
        );
        expect(result.map((e) => e.type), ['tun']);
      }
    });

    test('移动端(isDesktop=false)tun 模式不设 interfaceName', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.tun, 8890, isDesktop: false,
      );
      expect(result.any((e) => e.type == InboundType.tun), isTrue);
      expect(result.whereType<TunInbound>().single.interfaceName, isNull);
    });
  });

  group('merge 全链路', () {
    late AppDatabase db;
    late Directory tmpDir;
    late ProfileRepository profileRepo;
    late AppendRuleRepository ruleRepo;

    setUp(() async {
      // merge 全链路依赖：MMKV 系存储换 Memory、path_provider 通道指到临时目录
      SettingsStorage.mockInit();
      CsSettingsStorage.mockInit();
      CoreStorage.mockInit();
      tmpDir = await Directory.systemTemp.createTemp('merge_singbox_config_test');
      mockPathProviderChannel(tmpDir.path);

      db = AppDatabase(NativeDatabase.memory());
      profileRepo = ProfileRepository(
        db: db,
        pathOf: testProfilePathOf(tmpDir.path),
      );
      ruleRepo = AppendRuleRepository(db: db);
      await profileRepo.ready;
      await ruleRepo.ready;
      sl.registerSingleton<ProfileRepository>(profileRepo);
      sl.registerSingleton<AppendRuleRepository>(ruleRepo);
      // 按内核由系统服务启动的平台（Windows、Linux）测；与运行测试的主机无关
      MergeSingboxConfig.debugKernelRunsAsService = true;
    });

    tearDown(() async {
      MergeSingboxConfig.debugKernelRunsAsService = null;
      MergeSingboxConfig.debugSupportsProcessRules = null;
      sl.reset();
      await db.close();
      try {
        await tmpDir.delete(recursive: true);
      } catch (_) {}
    });

    /// 跑一次 merge 并把写出的 using_config.json 解析回 JSON Map。
    Future<Map<String, dynamic>> mergeAndRead() async {
      await MergeSingboxConfig.merge();
      final file = await CoreStorage().getUsingConfig();
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    }

    test('重写生效配置时，新的写完之前旧的一直完整：中途进程被结束也不会留下半截文件', () async {
      await profileRepo.addProfile(entry: _entryOf('示例订阅'), configJson: kMergeConfigJson);
      await MergeSingboxConfig.merge();
      final file = await CoreStorage().getUsingConfig();
      final before = await file.readAsString();
      // 一直开着旧文件：直接在原文件上清空再写的话，从这里读到的就不是原来的内容了
      final old = await file.open();
      addTearDown(old.close);

      SettingsStorage().testUrl = 'https://example.com/changed';
      await MergeSingboxConfig.merge();

      expect(utf8.decode(await old.read(before.length * 4)), before);
      expect(await file.readAsString(), contains('https://example.com/changed'));
    }, skip: Platform.isWindows ? 'Windows 上直接写原文件（内核可能正在读，换不了）' : false);

    test('指定了代理组的规则:走那个组;组不在了、没有成员、同名的不是组时走默认代理', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('示例订阅'),
        configJson: '{"dns":{},"inbounds":[{"type":"tun","tag":"tun"}],"outbounds":['
            '{"type":"selector","tag":"proxy","outbounds":["direct"]},'
            '{"type":"urltest","tag":"auto","outbounds":["direct"]},'
            '{"type":"selector","tag":"empty","outbounds":[]},'
            '{"type":"direct","tag":"direct"}],'
            '"route":{"final":"proxy","rules":[]}}',
      );
      for (final group in ['auto', 'gone', 'empty', 'direct']) {
        await ruleRepo.add(profileId: id, target: 'match:$group', ruleType: 'domain', value: '$group.example');
      }

      final merged = await mergeAndRead();
      final rules = _afterSniff(merged);

      expect({for (final r in rules.cast<Map<String, dynamic>>()) (r['domain'] as List).single: r['outbound']}, {
        'auto.example': 'auto',
        'gone.example': 'proxy',
        'empty.example': 'proxy',
        'direct.example': 'proxy',
      });
      expect(rules.cast<Map<String, dynamic>>().map((r) => r['action']), everyElement(RuleAction.route));
    });

    test('进程名、进程路径规则:写成不分大小写的路径正则;走代理的不含局域网地址和 DNS 查询', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('示例订阅'),
        configJson: '{"dns":{},"inbounds":[{"type":"tun","tag":"tun"}],"outbounds":['
            '{"type":"selector","tag":"proxy","outbounds":["direct"]},'
            '{"type":"urltest","tag":"auto","outbounds":["direct"]},'
            '{"type":"direct","tag":"direct"}],'
            '"route":{"final":"proxy","rules":[]}}',
      );
      for (final target in ['direct', 'reject', 'match', 'match:auto']) {
        await ruleRepo.add(profileId: id, target: target, ruleType: 'process_name', value: 'Example.exe');
      }
      await ruleRepo.add(profileId: id, target: 'direct', ruleType: 'process_path', value: r'C:\Tools (x86)\a.exe');

      final merged = await mergeAndRead();
      final rules = _afterSniff(merged);
      const name = r'(?i)(^|[\\/])Example\.exe$';
      expect(rules, [
        {'process_path_regex': [name], 'outbound': 'direct'},
        {'process_path_regex': [name], 'action': 'reject'},
        for (final group in ['proxy', 'auto'])
          {
            'type': 'logical',
            'mode': 'and',
            'rules': [
              {'process_path_regex': [name]},
              {'ip_is_private': true, 'invert': true},
              {'protocol': 'dns', 'invert': true},
            ],
            'action': 'route',
            'outbound': group,
          },
        {'process_path_regex': [r'(?i)^C:[\\/]Tools \(x86\)[\\/]a\.exe$'], 'outbound': 'direct'},
      ]);
      // 库里留着用户写的原文
      expect(ruleRepo.effectiveRules(id).first.value, 'Example.exe');
    });

    test('不支持进程规则的平台（如 macOS 沙盒）：合并时跳过 process_name / process_path，其余规则照常保留', () async {
      MergeSingboxConfig.debugSupportsProcessRules = false;
      final id = await profileRepo.addProfile(
        entry: _entryOf('macOS 订阅'),
        configJson: kMergeConfigJson,
      );
      await ruleRepo.add(profileId: id, target: 'reject', ruleType: 'process_name', value: 'clash_sing_app');
      await ruleRepo.add(profileId: id, target: 'direct', ruleType: 'process_path', value: '/usr/bin/curl');
      await ruleRepo.add(profileId: id, target: 'direct', ruleType: 'domain', value: 'keep.example.com');

      final merged = await mergeAndRead();
      final rules = _afterSniff(merged);

      expect(rules.any((r) => r.containsKey('process_path_regex') || r.containsKey('process_name') || r.containsKey('process_path')), isFalse);
      expect(rules.first['domain'], ['keep.example.com']);
      // 数据库中存量规则不被静默删除
      expect(ruleRepo.effectiveRules(id), hasLength(3));
    });

    test('订阅的 route.final 是直连:「代理」规则走第一个代理组,不跟着直连', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('示例订阅'),
        configJson: '{"dns":{},"inbounds":[{"type":"tun","tag":"tun"}],"outbounds":['
            '{"type":"direct","tag":"direct"},'
            '{"type":"selector","tag":"proxy","outbounds":["direct"]}],'
            '"route":{"final":"direct","rules":[]}}',
      );
      for (final target in ['match', 'match:gone']) {
        await ruleRepo.add(profileId: id, target: target, ruleType: 'domain', value: 'a.example');
      }

      final merged = await mergeAndRead();
      final route = merged['route'] as Map<String, dynamic>;
      expect(_afterSniff(merged).map((r) => r['outbound']), ['proxy', 'proxy']);
      expect(route['final'], 'direct');
    });

    test('两层附加规则:订阅在前、全局在后、原规则殿后,构造字段正确', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('订阅A'),
        configJson: kMergeConfigJson,
      );
      // 订阅层 2 条(position 0/1)+ 全局层 1 条(position 0)
      await ruleRepo.add(
        profileId: id,
        target: 'direct',
        ruleType: 'domain',
        value: 'sub-direct.example',
      );
      await ruleRepo.add(
        profileId: id,
        target: 'reject',
        ruleType: 'ip_cidr',
        value: '10.0.0.0/8',
      );
      await ruleRepo.add(
        profileId: null,
        target: 'match',
        ruleType: 'domain_keyword',
        value: 'global-match',
      );

      final merged = await mergeAndRead();
      final rules =
          _afterSniff(merged);

      // 顺序:订阅 p0 → 订阅 p1 → 全局 p0 → 原有规则
      expect(rules.length, 4);
      final subP0 = rules[0];
      expect(subP0['domain'], ['sub-direct.example']);
      expect(subP0['outbound'], OutboundType.direct);
      expect(subP0.containsKey('action'), isFalse);

      final subP1 = rules[1];
      expect(subP1['ip_cidr'], ['10.0.0.0/8']);
      expect(subP1['action'], RuleAction.reject);
      expect(subP1.containsKey('outbound'), isFalse);

      final globalP0 = rules[2];
      expect(globalP0['domain_keyword'], ['global-match']);
      expect(globalP0['action'], RuleAction.route);
      // route.final 缺省 → 兜底首个带成员的分组 tag(selector "proxy")
      expect(globalP0['outbound'], 'proxy');

      final original = rules[3];
      expect(original['domain'], ['preexisting.example']);
    });

    test('数字型规则(port/source_port)落库为文本后合并仍写为数字', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('订阅D'),
        configJson: kMergeConfigJson,
      );
      // 界面添加(传 int)与 LegacyMigrator(把旧 JSON 的 8080 toString)在 DB 里
      // 落成同一个状态:value 列是文本。sing-box 的 port/source_port 只接受
      // 数字,直接写 ["8080"] 会让整份配置被拒收(issue #24)。
      final portEntry = await ruleRepo.add(
        profileId: id,
        target: 'direct',
        ruleType: 'port',
        value: 8080,
      );
      final sourcePortEntry = await ruleRepo.add(
        profileId: null,
        target: 'reject',
        ruleType: 'source_port',
        value: 12345,
      );
      // 前置:确认落库的确实是字符串(bug 的输入形态),避免测试空转
      expect(portEntry.value, isA<String>());
      expect(sourcePortEntry.value, isA<String>());

      final merged = await mergeAndRead();
      final rules =
          _afterSniff(merged);

      final portRule = rules[0];
      expect(portRule['port'], [8080]);
      expect((portRule['port'] as List<dynamic>).single, isA<int>());

      final sourcePortRule = rules[1];
      expect(sourcePortRule['source_port'], [12345]);
      expect(
        (sourcePortRule['source_port'] as List<dynamic>).single,
        isA<int>(),
      );
    });

    for (final asService in [true, false]) {
      test('规则里内核不认的动作参数不写进生效配置，条件、认得的参数和别的规则不变（系统服务启动内核：$asService）', () async {
        MergeSingboxConfig.debugKernelRunsAsService = asService;
        // 每一项：订阅里的规则，写进生效配置的规则
        final routeRules = [
          (
            {'action': 'reject', 'domain': ['ads.example.com'], 'method': 'drop', 'outbound': 'direct'},
            {'action': 'reject', 'domain': ['ads.example.com'], 'method': 'drop'},
          ),
          (
            {'action': 'route-options', 'port': [443], 'udp_timeout': '1m', 'outbound': 'direct'},
            {'action': 'route-options', 'port': [443], 'udp_timeout': '1m'},
          ),
          (
            {
              'type': 'logical',
              'mode': 'or',
              'rules': [
                {'domain': ['b.example.com']},
                {'port': [853]},
              ],
              'action': 'reject',
              'outbound': '',
            },
            {
              'type': 'logical',
              'mode': 'or',
              'rules': [
                {'domain': ['b.example.com']},
                {'port': [853]},
              ],
              'action': 'reject',
            },
          ),
          (
            {'domain': ['c.example.com'], 'outbound': 'direct', 'udp_timeout': '1m'},
            {'domain': ['c.example.com'], 'outbound': 'direct', 'udp_timeout': '1m'},
          ),
        ];
        final dnsRules = [
          (
            {'action': 'reject', 'domain': ['ads.example.com'], 'no_drop': true, 'server': 'dns-a', 'disable_cache': true},
            {'action': 'reject', 'domain': ['ads.example.com'], 'no_drop': true},
          ),
          (
            {'action': 'route-options', 'domain': ['d.example.com'], 'server': 'dns-a', 'disable_cache': true},
            {'action': 'route-options', 'domain': ['d.example.com'], 'disable_cache': true},
          ),
          (
            {'domain': ['e.example.com'], 'server': 'dns-a', 'disable_cache': true},
            {'domain': ['e.example.com'], 'server': 'dns-a', 'disable_cache': true},
          ),
        ];
        await profileRepo.addProfile(
          entry: _entryOf('订阅'),
          configJson: jsonEncode({
            'dns': {
              'servers': [{'type': 'local', 'tag': 'dns-a'}],
              'rules': [for (final (from, _) in dnsRules) from],
            },
            'inbounds': [
              {'type': 'tun', 'tag': 'tun'},
            ],
            'outbounds': [{'type': 'direct', 'tag': 'direct'}],
            'route': {
              'rules': [for (final (from, _) in routeRules) from],
            },
          }),
        );

        final merged = await mergeAndRead();
        expect(_afterSniff(merged), [for (final (_, to) in routeRules) to]);
        expect((merged['dns'] as Map)['rules'], [for (final (_, to) in dnsRules) to]);
      });
    }

    test('带 sniff 的配置:自定义规则插到嗅探动作之后', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('订阅C'),
        configJson: kMergeConfigWithSniffJson,
      );
      await ruleRepo.add(
        profileId: id,
        target: 'reject',
        ruleType: 'domain_suffix',
        value: 'ctrip.com',
      );

      final merged = await mergeAndRead();
      final rules =
          (merged['route'] as Map<String, dynamic>)['rules'] as List<dynamic>;

      // 顺序:原始 sniff → 自定义规则 → 其余原始规则
      expect(rules.length, 3);
      expect((rules[0] as Map<String, dynamic>)['action'], RuleAction.sniff);
      final custom = rules[1] as Map<String, dynamic>;
      expect(custom['domain_suffix'], ['ctrip.com']);
      expect(custom['action'], RuleAction.reject);
      expect((rules[2] as Map<String, dynamic>)['domain'], ['preexisting.example']);
    });

    test('urltest 出站 url 按订阅回退链:profile 覆盖 → 全局 → 插件默认', () async {
      final id = await profileRepo.addProfile(
        entry: _entryOf('订阅B'),
        configJson: kMergeConfigJson,
      );

      // 分支 1:profile 定制值优先(即使全局也设了值)
      await profileRepo.updateProfile(
        profileRepo.getProfile(id)!.copyWith(testUrl: const Value('https://profile.test/204')),
      );
      SettingsStorage().testUrl = 'https://global.test/204';
      var merged = await mergeAndRead();
      expect(_urltestUrl(merged), 'https://profile.test/204');

      // 分支 2:profile 清空(null)回退全局设置
      await profileRepo.updateProfile(
        profileRepo.getProfile(id)!.copyWith(testUrl: const Value(null)),
      );
      merged = await mergeAndRead();
      expect(_urltestUrl(merged), 'https://global.test/204');

      // 分支 3:双空回退插件内置默认
      SettingsStorage().testUrl = null;
      merged = await mergeAndRead();
      expect(_urltestUrl(merged), FlutterSingBoxConstants.defaultTestUrl);
    });

    test('merge 后写交接键:selected_profile_name 为选中订阅名', () async {
      await profileRepo.addProfile(
        entry: _entryOf('选中订阅'),
        configJson: kMergeConfigJson,
      );
      await MergeSingboxConfig.merge();

      expect(CoreStorage.storage.getString('selected_profile_name'), '选中订阅');
      // 通知栏「下一个节点」在哪个组里换
      expect(CoreStorage.storage.getString('default_group'), 'proxy');
      // using_config 目录键同点写入,产物文件确实落盘
      final file = await CoreStorage().getUsingConfig();
      expect(await file.exists(), isTrue);
      expect(CoreStorage.storage.getString('using_config'), file.parent.path);
    });

    group('隧道协议栈写进生效配置', () {
      // 订阅里有一个 tun 入站和一个 mixed 入站（测试宿主不是桌面形态，tun 入站保留）
      final withTun = jsonEncode(
        (jsonDecode(kMergeConfigJson) as Map<String, dynamic>)
          ..['inbounds'] = [
            {'type': 'tun', 'tag': 'tun', 'address': ['172.19.0.1/30'], 'auto_route': true},
            {'type': 'mixed', 'tag': 'mixed', 'listen': '127.0.0.1', 'listen_port': 8890},
          ],
      );

      // stack 只在 Android 写：按内核不由系统服务启动的平台（Android）测
      setUp(() => MergeSingboxConfig.debugKernelRunsAsService = false);
      tearDown(() => debugResolveTunStack = null);

      Map<String, dynamic> inboundOf(Map<String, dynamic> merged, String type) =>
          (merged['inbounds'] as List<dynamic>).firstWhere((i) => (i as Map)['type'] == type)
              as Map<String, dynamic>;

      test('该用 gvisor 的设备：落盘的 tun 入站带 stack=gvisor，mixed 入站不带', () async {
        debugResolveTunStack = () async => 'gvisor';
        await profileRepo.addProfile(entry: _entryOf('a17'), configJson: withTun);
        final merged = await mergeAndRead();
        expect(inboundOf(merged, 'tun')['stack'], 'gvisor');
        expect(inboundOf(merged, 'tun')['auto_route'], isTrue);
        expect(inboundOf(merged, 'mixed').containsKey('stack'), isFalse);
      });

      for (final own in ['system', 'mixed']) {
        test('该用 gvisor 的设备：订阅的 tun 自带 stack=$own，落盘时换成 gvisor', () async {
          debugResolveTunStack = () async => 'gvisor';
          final config = jsonDecode(withTun) as Map<String, dynamic>;
          ((config['inbounds'] as List<dynamic>).first as Map<String, dynamic>)['stack'] = own;
          await profileRepo.addProfile(entry: _entryOf('own'), configJson: jsonEncode(config));
          final merged = await mergeAndRead();
          expect(inboundOf(merged, 'tun')['stack'], 'gvisor');
        });
      }

      test('不指定协议栈的设备：订阅的 tun 自带 stack 时保留', () async {
        debugResolveTunStack = () async => null;
        final config = jsonDecode(withTun) as Map<String, dynamic>;
        ((config['inbounds'] as List<dynamic>).first as Map<String, dynamic>)['stack'] = 'system';
        await profileRepo.addProfile(entry: _entryOf('own'), configJson: jsonEncode(config));
        final merged = await mergeAndRead();
        expect(inboundOf(merged, 'tun')['stack'], 'system');
      });

      test('不指定协议栈的设备：订阅没有自带时，落盘的配置里没有 stack', () async {
        debugResolveTunStack = () async => null;
        await profileRepo.addProfile(entry: _entryOf('a16'), configJson: withTun);
        final merged = await mergeAndRead();
        expect(inboundOf(merged, 'tun').containsKey('stack'), isFalse);
        expect(inboundOf(merged, 'mixed').containsKey('stack'), isFalse);
      });
    });

    /// 在测试存储根下预置内置规则集文件（merge 注入要求文件存在）。
    Future<Directory> createRuleSetFiles() async {
      final dir = Directory(p.join(tmpDir.path, 'rule-sets'));
      await dir.create(recursive: true);
      for (final name in RuleSetAssets.fileNames) {
        await File(p.join(dir.path, name)).writeAsBytes([1]);
      }
      return dir;
    }

    test('官方远端规则集缺少 initial_path 时注入内置绝对路径', () async {
      final ruleSetDir = await createRuleSetFiles();
      await profileRepo.addProfile(
        entry: _entryOf('规则集订阅'),
        configJson: kMergeConfigWithRuleSetsJson,
      );

      final merged = await mergeAndRead();
      final ruleSets =
          ((merged['route'] as Map<String, dynamic>)['rule_set'] as List<dynamic>)
              .cast<Map<String, dynamic>>();

      for (final tag in RuleSetAssets.fileNames) {
        final ruleSet = ruleSets.firstWhere(
          (e) => e['tag'] == tag.replaceAll('.srs', ''),
        );
        expect(
          ruleSet['initial_path'],
          p.join(ruleSetDir.path, tag),
          reason: '$tag 应注入本地兜底路径',
        );
      }
    });

    test('已有且文件有效的 initial_path 不被 merge 覆盖', () async {
      await createRuleSetFiles();
      final custom = File(p.join(tmpDir.path, 'custom.srs'));
      await custom.writeAsBytes([9]);
      await profileRepo.addProfile(
        entry: _entryOf('自定义兜底订阅'),
        configJson: _configWithRuleSets(geoipInitialPath: custom.path),
      );

      final merged = await mergeAndRead();
      final ruleSets =
          ((merged['route'] as Map<String, dynamic>)['rule_set'] as List<dynamic>)
              .cast<Map<String, dynamic>>();

      expect(ruleSets.first['initial_path'], custom.path);
    });

    test('插件模板经过这一步，顶层段、日志、缓存设置、入站和出站都不变', () async {
      final template = jsonDecode(
        await rootBundle.loadString(FlutterSingBoxConstants.templateConfig),
      ) as Map<String, dynamic>;
      // 模板本身的出站为空，填入模板生成的订阅里典型的分组与已建模类型的节点
      template['outbounds'] = [
        {
          'type': 'selector',
          'tag': 'proxy',
          'outbounds': ['auto', 'node-a', 'node-b', 'direct'],
          'default': 'node-a',
        },
        {'type': 'urltest', 'tag': 'auto', 'outbounds': ['node-a', 'node-b']},
        {'type': 'socks', 'tag': 'node-a', 'server': 'example.com', 'server_port': 1080},
        {
          'type': 'shadowsocks',
          'tag': 'node-b',
          'server': 'example.com',
          'server_port': 8388,
          'method': 'aes-128-gcm',
          'password': 'example-password',
        },
        {'type': 'direct', 'tag': 'direct'},
      ];
      await profileRepo.addProfile(
        entry: _entryOf('模板订阅'),
        configJson: jsonEncode(template),
      );

      final merged = await mergeAndRead();

      expect(merged.keys.toSet(), template.keys.toSet());
      expect(merged['log'], template['log']);
      expect(merged['http_clients'], template['http_clients']);
      expect(
        (merged['experimental'] as Map<String, dynamic>)['cache_file'],
        (template['experimental'] as Map<String, dynamic>)['cache_file'],
      );
      List<Object?> field(Map<String, dynamic> config, String section, String key) =>
          (config[section] as List<dynamic>)
              .map((e) => (e as Map<String, dynamic>)[key])
              .toList();
      expect(field(merged, 'inbounds', 'type'), field(template, 'inbounds', 'type'));
      expect(field(merged, 'inbounds', 'listen'), field(template, 'inbounds', 'listen'));
      // 桌面 tun 模式的 interface_name 由 applyModeToInbounds 写，stack 只在 Android 写，
      // 都不属于这一步；按类型取第一个 tun，与合并时的选取规则一致
      Map<String, dynamic> firstTun(Map<String, dynamic> config) =>
          (config['inbounds'] as List<dynamic>)
              .cast<Map<String, dynamic>>()
              .firstWhere((e) => e['type'] == 'tun');
      final tun = Map<String, dynamic>.of(firstTun(merged))
        ..remove('interface_name')
        ..remove('stack');
      expect(tun, firstTun(template));
      expect(field(merged, 'outbounds', 'tag'), field(template, 'outbounds', 'tag'));
      expect(field(merged, 'outbounds', 'type'), field(template, 'outbounds', 'type'));
      final selector = _outboundOf(merged, 'proxy');
      expect(selector?['outbounds'], ['auto', 'node-a', 'node-b', 'direct']);
      expect(selector?['default'], 'node-a');
      expect(_outboundOf(merged, 'auto')?['outbounds'], ['node-a', 'node-b']);
    });

    // 内核只在开着缓存时存下各分组选着的节点；不存的话，断开再连、更新订阅后都回到分组的默认成员
    // （没写时是第一个），它是直连时流量就不再走代理。安卓的内核总是开着缓存
    for (final (name, experimental) in <(String, Map<String, dynamic>?)>[
      ('没有 experimental', null),
      ('没写缓存设置', {}),
      ('写了关闭', {
        'cache_file': {'enabled': false, 'store_fakeip': true, 'store_dns': true},
      }),
    ]) {
      test('订阅$name：缓存照样打开，只用来记选着的节点，不存访问过的域名', () async {
        final config = jsonDecode(kMergeConfigWithExtraFieldsJson) as Map<String, dynamic>..remove('experimental');
        if (experimental != null) config['experimental'] = experimental;
        await profileRepo.addProfile(entry: _entryOf('示例订阅'), configJson: jsonEncode(config));
        final written = (await mergeAndRead())['experimental'] as Map<String, dynamic>;
        expect(written['cache_file'], {'enabled': true, 'cache_id': startsWith('profile-')});
        expect(written['clash_api'], isNotNull);
      });
    }

    test('订阅自己写了控制接口的设置：不用它的，只允许本机来源', () async {
      final config = jsonDecode(kMergeConfigWithExtraFieldsJson) as Map<String, dynamic>;
      config['experimental'] = {
        'clash_api': {'external_controller': '0.0.0.0:9999', 'access_control_allow_origin': ['*']},
      };
      await profileRepo.addProfile(entry: _entryOf('示例订阅'), configJson: jsonEncode(config));
      final written = (await mergeAndRead())['experimental'] as Map<String, dynamic>;
      expect(written['clash_api'], {
        'external_controller': startsWith('127.0.0.1:'),
        'access_control_allow_origin': ['http://127.0.0.1'],
      });
    });

    test('订阅没开缓存：选着的节点按订阅分开记，不拿别的订阅在同名分组里选的；自己开了的不动', () async {
      final config = jsonDecode(kMergeConfigWithExtraFieldsJson) as Map<String, dynamic>;
      final id = await profileRepo.addProfile(entry: _entryOf('自己开了'), configJson: jsonEncode(config));
      Map<String, dynamic> cacheOf(Map<String, dynamic> merged) =>
          (merged['experimental'] as Map<String, dynamic>)['cache_file'] as Map<String, dynamic>;
      expect(cacheOf(await mergeAndRead()).containsKey('cache_id'), isFalse);

      final off = await profileRepo.addProfile(
        entry: _entryOf('没开'),
        configJson: jsonEncode(config..remove('experimental')),
      );
      await profileRepo.selectProfile(off);
      expect(off, isNot(id));
      expect(cacheOf(await mergeAndRead())['cache_id'], 'profile-$off');
    });

    // 内核自己记着时用它记的；没有记（升级前的内核没开缓存、缓存文件没了）时用配置里的默认成员
    group('主页写着「连接后使用」的节点，写成分组的默认成员', () {
      const nodes = [
        {'type': 'socks', 'tag': 'node-a', 'server': 'example.com', 'server_port': 1080},
        {'type': 'socks', 'tag': 'node-b', 'server': 'example.com', 'server_port': 1081},
        {'type': 'direct', 'tag': 'direct'},
      ];
      const proxy = {'type': 'selector', 'tag': 'proxy', 'outbounds': ['direct', 'auto', 'node-a', 'node-b']};
      const auto = {'type': 'urltest', 'tag': 'auto', 'outbounds': ['node-a', 'node-b']};

      Future<int> add(List<Map<String, dynamic>> groups) => profileRepo.addProfile(
        entry: _entryOf('示例订阅'),
        configJson: _subscription(
          outbounds: [...groups, ...nodes],
          route: {'rules': <Object>[], 'final': groups.first['tag']},
        ),
      );

      Object? defaultOf(Map<String, dynamic> merged, String tag) => _outboundOf(merged, tag)!['default'];

      test('选着的节点还在：连上就是它；没有记着的分组不动', () async {
        final id = await add([
          proxy,
          {...proxy, 'tag': 'video', 'default': 'node-a'},
          auto,
        ]);
        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'node-b'});
        final merged = await mergeAndRead();
        expect(defaultOf(merged, 'proxy'), 'node-b');
        expect(defaultOf(merged, 'video'), 'node-a');
      });

      test('不是主页显示的分组，选着直连的还是直连', () async {
        final id = await add([proxy, {...proxy, 'tag': 'video', 'outbounds': ['node-a', 'direct']}, auto]);
        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'node-b', 'video': 'direct'});
        expect(defaultOf(await mergeAndRead(), 'video'), 'direct');
      });

      test('别的订阅记着的不用', () async {
        final id = await add([proxy, auto]);
        SettingsStorage().rememberSelectedOutbounds(id + 1, {'proxy': 'node-b'});
        expect(defaultOf(await mergeAndRead(), 'proxy'), 'auto', reason: '自己的没有选过，直连排第一位的换成第一个走代理的');
      });

      test('选着的节点不在订阅里了，默认成员是直连：换成组里第一个走代理的，不落到直连', () async {
        final id = await add([
          {'type': 'selector', 'tag': 'proxy', 'outbounds': ['direct', 'cn', 'missing-is-fine', 'auto', 'node-a']},
          // 这一组自己也落到直连，不算走代理
          {'type': 'selector', 'tag': 'cn', 'outbounds': ['direct', 'node-a']},
          {'type': 'socks', 'tag': 'missing-is-fine', 'server': 'example.com', 'server_port': 1082},
          auto,
        ]);
        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'gone'});
        expect(defaultOf(await mergeAndRead(), 'proxy'), 'missing-is-fine');
      });

      test('几层分组里选着的都不在了：上面一层也不落到直连', () async {
        final id = await add([
          {'type': 'selector', 'tag': 'proxy', 'outbounds': ['direct', 'japan']},
          {'type': 'selector', 'tag': 'japan', 'outbounds': ['direct', 'node-a']},
        ]);
        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'gone', 'japan': 'gone'});
        final merged = await mergeAndRead();
        expect([defaultOf(merged, 'proxy'), defaultOf(merged, 'japan')], ['japan', 'node-a']);
      });

      test('分组后面有同名的直连出站，选着的节点不在了：合并照样结束，默认成员换成走代理的', () async {
        final id = await add([
          {'type': 'selector', 'tag': 'proxy', 'outbounds': ['direct', 'node-a']},
          {'type': 'direct', 'tag': 'proxy'},
        ]);
        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'gone'});
        expect(defaultOf(await mergeAndRead(), 'proxy'), 'node-a');
      });

      test('安卓上 endpoint 也算走代理', () async {
        MergeSingboxConfig.debugKernelRunsAsService = false;
        final id = await profileRepo.addProfile(
          entry: _entryOf('示例订阅'),
          configJson: _subscription(
            outbounds: [
              {'type': 'selector', 'tag': 'proxy', 'outbounds': ['direct', 'wg', 'node-a']},
              ...nodes,
            ],
            route: {'rules': <Object>[], 'final': 'proxy'},
            endpoints: [
              {'type': 'wireguard', 'tag': 'wg'},
            ],
          ),
        );
        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'gone'});
        expect(defaultOf(await mergeAndRead(), 'proxy'), 'wg');
      });

      test('选着的节点不在订阅里了，默认成员走代理，或整组只有直连：照订阅写的', () async {
        final id = await add([
          {'type': 'selector', 'tag': 'proxy', 'outbounds': ['auto', 'node-a', 'direct']},
          {'type': 'selector', 'tag': 'cn', 'outbounds': ['direct']},
          auto,
        ]);
        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'gone', 'cn': 'gone'});
        final merged = await mergeAndRead();
        expect(defaultOf(merged, 'proxy'), isNull);
        expect(defaultOf(merged, 'cn'), isNull);
      });

      test('旧版本没有记各组选着的节点，只记了主页写的那一个：从默认分组一路选到它', () async {
        final id = await add([
          proxy,
          {'type': 'selector', 'tag': 'video', 'outbounds': ['direct', 'auto', 'proxy']},
          auto,
        ]);
        expect(defaultOf(await mergeAndRead(), 'proxy'), 'auto');
        SettingsStorage().rememberLast(profileId: id, node: 'node-b', group: 'proxy', mode: 'Rule');
        expect(defaultOf(await mergeAndRead(), 'proxy'), 'node-b');

        // 用的是自动选择组：节点由它自己挑，只把上面那一层选到它
        SettingsStorage().forgetSelectedOutbounds(id);
        SettingsStorage().rememberLast(profileId: id, node: 'node-b', group: 'auto', mode: 'Rule');
        final merged = await mergeAndRead();
        expect(defaultOf(merged, 'proxy'), 'auto');
        expect(defaultOf(merged, 'video'), isNull, reason: '不在这条路上的分组不动');
      });

      test('只记了主页写的那一个，隔着几层分组：选最短的一条路，别的分组不动', () async {
        final id = await add([
          {'type': 'selector', 'tag': 'proxy', 'outbounds': ['direct', 'video', 'asia']},
          {'type': 'selector', 'tag': 'video', 'outbounds': ['direct', 'asia']},
          {'type': 'selector', 'tag': 'asia', 'outbounds': ['direct', 'japan']},
          {'type': 'selector', 'tag': 'japan', 'outbounds': ['direct', 'node-a', 'node-b']},
        ]);
        SettingsStorage().rememberLast(profileId: id, node: 'node-b', group: 'japan', mode: 'Rule');
        final merged = await mergeAndRead();
        expect(
          [for (final tag in ['proxy', 'video', 'asia', 'japan']) defaultOf(merged, tag)],
          ['asia', null, 'japan', 'node-b'], //
        );
      });

      test('只记了主页写的那一个，订阅更新后一个组都没有：配置照常写出来', () async {
        final id = await profileRepo.addProfile(
          entry: _entryOf('示例订阅'),
          configJson: _subscription(
            outbounds: [
              {'type': 'socks', 'tag': 'only-node', 'server': 'example.com', 'server_port': 1083},
            ],
          ),
        );
        SettingsStorage().rememberLast(profileId: id, node: 'node-b', group: 'proxy', mode: 'Rule');
        expect(_outboundOf(await mergeAndRead(), 'only-node'), isNotNull);
      });

      test('换到别的订阅再换回来：还是这个订阅原来选着的', () async {
        final first = await add([proxy, auto]);
        final second = await add([proxy, auto]);
        SettingsStorage().rememberSelectedOutbounds(first, {'proxy': 'node-b'});
        await profileRepo.selectProfile(second);
        SettingsStorage().rememberSelectedOutbounds(second, {'proxy': 'node-a'});
        expect(defaultOf(await mergeAndRead(), 'proxy'), 'node-a');
        await profileRepo.selectProfile(first);
        expect(defaultOf(await mergeAndRead(), 'proxy'), 'node-b');
      });

      test('旧版本只记了主页写的那一个：打开过新版本以后换到别的订阅，再换回来还是它', () async {
        final first = await add([proxy, auto]);
        final second = await add([proxy, auto]);
        SettingsStorage().rememberLast(profileId: first, node: 'node-b', group: 'proxy', mode: 'Rule');
        await MergeSingboxConfig.merge();
        SettingsStorage().rememberLast(profileId: second, node: 'node-a', group: 'proxy', mode: 'Rule');
        SettingsStorage().rememberSelectedOutbounds(second, {'proxy': 'node-a'});
        expect(defaultOf(await mergeAndRead(), 'proxy'), 'node-b');
      });

      test('合并以后又换了节点：连接前补写；没有换就不重写', () async {
        final id = await add([proxy, auto]);
        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'node-a'});
        await MergeSingboxConfig.merge();
        final file = await CoreStorage().getUsingConfig();

        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'node-b'});
        await MergeSingboxConfig.refreshSelected();
        expect(defaultOf(jsonDecode(await file.readAsString()) as Map<String, dynamic>, 'proxy'), 'node-b');

        await file.delete();
        await MergeSingboxConfig.refreshSelected();
        expect(await file.exists(), isFalse);
      });
    });

    group('订阅只决定节点、DNS 和路由', () {
      late Map<String, dynamic> merged;

      setUp(() async {
        await profileRepo.addProfile(
          entry: _entryOf('带额外字段的订阅'),
          configJson: kMergeConfigWithExtraFieldsJson,
        );
        merged = await mergeAndRead();
      });

      test('顶层只保留已知段，其余段不写进生效配置', () {
        expect(
          merged.keys.toSet(),
          {'log', 'dns', 'ntp', 'http_clients', 'inbounds', 'outbounds', 'route', 'experimental'},
        );
      });

      test('日志不写到订阅指定的文件', () {
        final log = merged['log'] as Map<String, dynamic>;
        expect(log.containsKey('output'), isFalse);
        expect(log['level'], 'info', reason: '级别等其余字段照旧');
      });

      test('experimental 只保留缓存开关和 App 的 Clash API，缓存文件用默认位置', () {
        final experimental = merged['experimental'] as Map<String, dynamic>;
        expect(experimental.keys.toSet(), {'cache_file', 'clash_api'});
        final cacheFile = experimental['cache_file'] as Map<String, dynamic>;
        expect(cacheFile.containsKey('path'), isFalse);
        expect(cacheFile['enabled'], isTrue);
      });

      test('入站只保留 tun 和 mixed，mixed 只监听本机', () {
        final inbounds =
            (merged['inbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
        expect(inbounds.map((e) => e['type']), ['tun', 'mixed']);
        expect(inbounds.last['listen'], '127.0.0.1');
      });

      test('未建模类型的出站与 endpoint 换成同 tag 的 block 出站，分组里改用别的节点', () {
        final outbounds =
            (merged['outbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
        expect(
          outbounds.map((e) => e['tag']),
          ['proxy', 'auto', 'node-a', 'node-x', 'direct', 'ep-a'],
        );
        expect(_outboundOf(merged, 'node-x'), {'type': 'block', 'tag': 'node-x'});
        expect(_outboundOf(merged, 'ep-a'), {'type': 'block', 'tag': 'ep-a'});
        final selector = outbounds.first;
        expect(selector['outbounds'], ['node-a', 'direct']);
        expect(selector['default'], 'node-a');
        expect(outbounds[1]['outbounds'], ['node-a']);
      });
    });

    group('订阅限制的边界', () {
      test('内核不由系统服务启动的平台（Android 等）不做限制', () async {
        MergeSingboxConfig.debugKernelRunsAsService = false;
        await profileRepo.addProfile(
          entry: _entryOf('带额外字段的订阅'),
          configJson: kMergeConfigWithExtraFieldsJson,
        );
        final merged = await mergeAndRead();
        expect(merged['endpoints'], [
          {'type': 'example-endpoint', 'tag': 'ep-a'},
        ]);
        expect(_outboundOf(merged, 'node-x')?['type'], 'example-outbound');
        expect((merged['log'] as Map<String, dynamic>)['output'], 'extra/box.log');
      });

      test('ntp 保留，但不写系统时钟', () async {
        await profileRepo.addProfile(
          entry: _entryOf('带 ntp 的订阅'),
          configJson: jsonEncode({
            ...jsonDecode(_subscription(outbounds: [
              {'type': 'direct', 'tag': 'direct'},
            ])) as Map<String, dynamic>,
            'ntp': {
              'enabled': true,
              'server': 'time.example.com',
              'write_to_system': true,
              'Write_To_System': true,
            },
          }),
        );
        final merged = await mergeAndRead();
        final ntp = merged['ntp'] as Map<String, dynamic>;
        expect(ntp['server'], 'time.example.com');
        expect(
          ntp.keys.where((k) => k.toLowerCase() == 'write_to_system'),
          isEmpty,
        );
      });

      test('任何位置的 netns、protect_path 都去掉（含大小写变体）', () async {
        await profileRepo.addProfile(
          entry: _entryOf('带 netns 的订阅'),
          configJson: jsonEncode({
            'dns': {
              'servers': [
                {'type': 'udp', 'tag': 'dns-a', 'server': '192.0.2.1', 'netns': 'ns-a'},
              ],
            },
            'http_clients': [
              {'tag': 'default', 'NetNS': 'ns-a', 'protect_path': '/tmp/example.sock'},
            ],
            'inbounds': [
              {'type': 'tun', 'tag': 'tun', 'netns': 'ns-a'},
            ],
            'outbounds': [
              {
                'type': 'socks',
                'tag': 'node-a',
                'server': 'example.com',
                'server_port': 1080,
                'netns': 'ns-a',
                'protect_path': '/tmp/example.sock',
              },
              {'type': 'direct', 'tag': 'direct'},
            ],
            'route': {'rules': <Object>[]},
          }),
        );
        final merged = await mergeAndRead();
        final keys = _allKeys(merged).map((k) => k.toLowerCase()).toSet();
        expect(keys.contains('netns'), isFalse);
        expect(keys.contains('protect_path'), isFalse);
        expect(_outboundOf(merged, 'node-a')?['server'], 'example.com');
      });

      test('入站只保留第一个 tun', () async {
        await profileRepo.addProfile(
          entry: _entryOf('两个 tun 的订阅'),
          configJson: _subscription(
            inbounds: [
              {'type': 'tun', 'tag': 'tun'},
              {'type': 'tun', 'tag': 'tun-b', 'interface_name': 'example-tun'},
            ],
            outbounds: [
              {'type': 'direct', 'tag': 'direct'},
            ],
          ),
        );
        final merged = await mergeAndRead();
        final inbounds =
            (merged['inbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
        expect(inbounds.where((e) => e['type'] == 'tun').map((e) => e['tag']), ['tun']);
      });

      test('未建模出站的 tag 不是字符串时合并不出错，原位换成 tag 为空的 block，后面的出站不前移', () async {
        await profileRepo.addProfile(
          entry: _entryOf('tag 不是字符串的订阅'),
          configJson: _subscription(
            outbounds: [
              {'type': 'tor', 'tag': 7},
              {'type': 'direct', 'tag': 'direct'},
            ],
          ),
        );
        final merged = await mergeAndRead();
        final outbounds =
            (merged['outbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
        // 没有 route.final 时内核用第一个出站作默认出站：它仍是 block，不是 direct
        expect((merged['route'] as Map<String, dynamic>).containsKey('final'), isFalse);
        expect(outbounds.map((e) => e['type']), ['block', 'direct']);
        expect(outbounds.first['tag'] ?? '', '');
      });
    });

    group('订阅里的 mixed 入站', () {
      test('mixed 入站只保留 tag：tls、证书提供器、系统代理和用户都不进生效配置', () async {
        await profileRepo.addProfile(
          entry: _entryOf('mixed 带 tls 的订阅'),
          configJson: _subscription(
            inbounds: [
              {
                'type': 'tun',
                'tag': 'tun',
                'address': ['172.19.0.1/30'],
                'tls': {'enabled': true},
              },
              {
                'type': 'mixed',
                'tag': 'mixed-in',
                'listen': '0.0.0.0',
                'listen_port': 8890,
                'set_system_proxy': true,
                'users': [
                  {'username': 'user-a', 'password': 'pass-a'},
                ],
                'tls': {
                  'enabled': true,
                  'certificate_provider': {
                    'type': 'acme',
                    'domain': ['example.com'],
                    'data_directory': 'acme-data',
                  },
                },
              },
            ],
            outbounds: [
              {'type': 'direct', 'tag': 'direct'},
            ],
          ),
        );

        final merged = await mergeAndRead();
        final inbounds =
            (merged['inbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
        final mixed = inbounds.firstWhere((e) => e['type'] == 'mixed');
        expect(
          mixed.keys.toSet(),
          {'type', 'tag', 'listen', 'listen_port'},
          reason: 'mixed 入站除 tag 外的订阅字段应全部不进生效配置',
        );
        expect(mixed['tag'], 'mixed-in');
        expect(mixed['listen'], '127.0.0.1');
        expect(mixed['listen_port'], CsSettingsStorage().mixedPort);
        final tun = inbounds.firstWhere((e) => e['type'] == 'tun');
        expect(tun.containsKey('tls'), isFalse, reason: 'tun 入站没有 tls');
      });

      test('只留第一个 mixed 入站：多个 mixed 不会在同一地址端口上冲突', () async {
        await profileRepo.addProfile(
          entry: _entryOf('两个 mixed 的订阅'),
          configJson: _subscription(
            inbounds: [
              {'type': 'tun', 'tag': 'tun', 'address': ['172.19.0.1/30']},
              {'type': 'mixed', 'tag': 'mixed-a', 'listen': '127.0.0.1'},
              {'type': 'mixed', 'tag': 'mixed-b', 'listen': '::1'},
            ],
            outbounds: [
              {'type': 'direct', 'tag': 'direct'},
            ],
          ),
        );

        final merged = await mergeAndRead();
        final inbounds =
            (merged['inbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
        expect(
          inbounds.map((e) => e['tag']).toList(),
          ['tun', 'mixed-a'],
          reason: '生效配置只应有一个 mixed 入站，且是订阅里的第一个',
        );
      });
    });

    group('被删出站与 endpoint 的引用', () {
      test('失效引用改为 block 占位：只有 endpoint 被删时 route.final 仍能解析，分组里改用别的节点', () async {
        await profileRepo.addProfile(
          entry: _entryOf('只有 endpoint 的订阅'),
          configJson: _subscription(
            outbounds: [
              {'type': 'selector', 'tag': 'proxy', 'outbounds': ['ep-a', 'node-a']},
              {'type': 'socks', 'tag': 'node-a', 'server': 'example.com', 'server_port': 1080},
              {'type': 'direct', 'tag': 'direct'},
            ],
            endpoints: [
              {
                'type': 'wireguard',
                'tag': 'ep-a',
                'address': ['10.0.0.2/32'],
                'private_key': 'example-private-key',
              },
            ],
            route: {'rules': <Object>[], 'final': 'ep-a'},
          ),
        );

        final merged = await mergeAndRead();
        expect(merged.containsKey('endpoints'), isFalse);
        expect(
          _outboundOf(merged, 'ep-a'),
          {'type': 'block', 'tag': 'ep-a'},
          reason: '被删的 endpoint 应保留为同 tag 的 block 占位（不带原字段）',
        );
        expect(_outboundOf(merged, 'proxy')?['outbounds'], ['node-a']);
        expect((merged['route'] as Map<String, dynamic>)['final'], 'ep-a');
      });

      test('失效引用改为 block 占位：分组只含被删出站时成员不变，原字段不进生效配置', () async {
        await profileRepo.addProfile(
          entry: _entryOf('分组只含被删出站的订阅'),
          configJson: _subscription(
            outbounds: [
              {'type': 'urltest', 'tag': 'auto', 'outbounds': ['node-x']},
              {
                'type': 'tor',
                'tag': 'node-x',
                'executable_path': 'extra/tor',
                'data_directory': 'extra/tor-data',
              },
              {'type': 'direct', 'tag': 'direct'},
            ],
          ),
        );

        final merged = await mergeAndRead();
        expect(
          _outboundOf(merged, 'auto')?['outbounds'],
          ['node-x'],
          reason: '分组成员里被删出站应保留为同 tag 的 block 占位，分组不变空',
        );
        expect(_outboundOf(merged, 'node-x'), {'type': 'block', 'tag': 'node-x'});
        expect(jsonEncode(merged).contains('executable_path'), isFalse);
        expect(jsonEncode(merged).contains('data_directory'), isFalse);
      });

      test('失效引用改为 block 占位：endpoint 与已有出站重名或 tag 不是字符串时不追加，无 tag 时用下标', () async {
        await profileRepo.addProfile(
          entry: _entryOf('endpoint 重名的订阅'),
          configJson: _subscription(
            outbounds: [
              {'type': 'selector', 'tag': 'proxy', 'outbounds': ['node-a', 'ep-a']},
              {'type': 'socks', 'tag': 'node-a', 'server': 'example.com', 'server_port': 1080},
              {'type': 'direct', 'tag': 'direct'},
            ],
            endpoints: [
              {'type': 'wireguard', 'tag': 'node-a'},
              {'type': 'wireguard', 'tag': 'ep-a'},
              {'type': 'wireguard', 'tag': 'ep-a'},
              {'type': 'wireguard'},
              {'type': 'wireguard', 'tag': 7},
              {'type': 'wireguard', 'tag': ''},
            ],
          ),
        );

        final merged = await mergeAndRead();
        final outbounds =
            (merged['outbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
        expect(
          outbounds.map((e) => e['tag']).toList(),
          ['proxy', 'node-a', 'direct', 'ep-a', '3', '5'],
          reason: '不重名的 endpoint 应保留为 block 占位（tag 缺省或为空时用下标），'
              '重名的和 tag 不是字符串的不追加',
        );
        expect(_outboundOf(merged, 'node-a')?['type'], 'socks');
        expect(_outboundOf(merged, 'ep-a'), {'type': 'block', 'tag': 'ep-a'});
      });

      test('按下标起 tag 的 endpoint：无 tag 时用下标作 block 占位，route.final 仍能解析，分组里改用别的节点', () async {
        await profileRepo.addProfile(
          entry: _entryOf('endpoint 无 tag 的订阅'),
          configJson: _subscription(
            outbounds: [
              {'type': 'selector', 'tag': 'proxy', 'outbounds': ['0', 'node-a']},
              {'type': 'socks', 'tag': 'node-a', 'server': 'example.com', 'server_port': 1080},
              {'type': 'direct', 'tag': 'direct'},
            ],
            endpoints: [
              {
                'type': 'wireguard',
                'address': ['10.0.0.2/32'],
                'private_key': 'example-private-key',
              },
            ],
            route: {'rules': <Object>[], 'final': '0'},
          ),
        );

        final merged = await mergeAndRead();
        expect(merged.containsKey('endpoints'), isFalse);
        expect(
          _outboundOf(merged, '0'),
          {'type': 'block', 'tag': '0'},
          reason: '没有 tag 的 endpoint 应保留为以下标为 tag 的 block 占位',
        );
        expect(_outboundOf(merged, 'proxy')?['outbounds'], ['node-a']);
        expect((merged['route'] as Map<String, dynamic>)['final'], '0');
      });

      test('按下标起 tag 的 endpoint：下标与按下标起 tag 的出站或显式 tag 重名时不追加', () async {
        await profileRepo.addProfile(
          entry: _entryOf('endpoint 下标与出站重名的订阅'),
          configJson: _subscription(
            outbounds: [
              {'type': 'example-outbound', 'path': 'extra/tool'},
              {'type': 'socks', 'tag': '1', 'server': 'example.com', 'server_port': 1080},
              {'type': 'direct', 'tag': 'direct'},
            ],
            endpoints: [
              {'type': 'wireguard'},
              {'type': 'wireguard'},
            ],
          ),
        );

        final merged = await mergeAndRead();
        final outbounds =
            (merged['outbounds'] as List<dynamic>).cast<Map<String, dynamic>>();
        expect(
          outbounds,
          [
            {'type': 'block', 'tag': ''},
            {'type': 'socks', 'tag': '1', 'server': 'example.com', 'server_port': 1080},
            {'type': 'direct', 'tag': 'direct'},
          ],
          reason: '没有 tag 的未建模出站应原位换成 tag 为空的 block（内核按同一下标起 tag），'
              '下标与出站重名的 endpoint 不追加，否则内核报出站 tag 重复',
        );
      });

      test('被删出站不让流量改走直连：首位被删且没有 route.final 时默认出站是 block', () async {
        await profileRepo.addProfile(
          entry: _entryOf('首位被删的订阅'),
          configJson: _subscription(
            outbounds: [
              {'type': 'tor', 'tag': 'node-x', 'executable_path': 'extra/tor'},
              {'type': 'direct', 'tag': 'direct'},
            ],
          ),
        );

        final merged = await mergeAndRead();
        expect(
          (merged['outbounds'] as List<dynamic>).first,
          {'type': 'block', 'tag': 'node-x'},
          reason: '首位被删出站应保留为 block 占位，流量不应改走 direct',
        );
        expect((merged['route'] as Map<String, dynamic>).containsKey('final'), isFalse);
      });

      test('被删出站不让流量改走直连：selector default 指向被删出站时保留', () async {
        await profileRepo.addProfile(
          entry: _entryOf('default 被删的订阅'),
          configJson: _subscription(
            outbounds: [
              {
                'type': 'selector',
                'tag': 'proxy',
                'outbounds': ['direct', 'node-x'],
                'default': 'node-x',
              },
              {'type': 'tor', 'tag': 'node-x', 'executable_path': 'extra/tor'},
              {'type': 'direct', 'tag': 'direct'},
            ],
          ),
        );

        final merged = await mergeAndRead();
        final selector = _outboundOf(merged, 'proxy')!;
        expect(
          selector['default'],
          'node-x',
          reason: 'selector default 应仍指向 block 占位，流量不应改走 direct',
        );
        expect(selector['outbounds'], ['direct', 'node-x']);
        expect(_outboundOf(merged, 'node-x'), {'type': 'block', 'tag': 'node-x'});
      });
    });

    group('订阅里的 tun 入站', () {
      /// 原生订阅的第一个 tun 带主机路由与防火墙参数，路由规则按 tag 引用它。
      final subscriptionWithTun = _subscription(
        inbounds: [
          {
            'type': 'tun',
            'tag': 'tun-a',
            'address': ['198.51.100.1/30'],
            'mtu': 9000,
            'auto_route': false,
            'iproute2_rule_index': 100,
            'iproute2_table_index': 254,
            'auto_redirect': true,
            'auto_redirect_input_mark': '0x2023',
            'route_exclude_address': ['192.0.2.0/24'],
            'include_interface': ['eth0'],
            'loopback_address': ['203.0.113.1'],
            'udp_timeout': '5m',
            'bind_interface': 'eth0',
          },
        ],
        outbounds: [
          {'type': 'direct', 'tag': 'direct'},
        ],
        route: {
          'rules': [
            {'inbound': ['tun-a'], 'outbound': 'direct'},
          ],
        },
      );

      /// 去掉后面的步骤写的字段（桌面 tun 模式的 interface_name、Android 上的
      /// stack），只看本步的结果。
      Map<String, dynamic> tunOf(Map<String, dynamic> merged) =>
          Map<String, dynamic>.of(
            (merged['inbounds'] as List<dynamic>)
                .cast<Map<String, dynamic>>()
                .firstWhere((e) => e['type'] == 'tun'),
          )
            ..remove('interface_name')
            ..remove('stack');

      test('tun 入站由 App 决定：订阅给的主机路由与防火墙参数不进生效配置，tag 保留', () async {
        await profileRepo.addProfile(
          entry: _entryOf('带主机路由参数的订阅'),
          configJson: subscriptionWithTun,
        );
        final template = jsonDecode(
          await rootBundle.loadString(FlutterSingBoxConstants.templateConfig),
        ) as Map<String, dynamic>;
        // 按类型取模板的第一个 tun，与合并时的选取规则一致
        final expected = Map<String, dynamic>.of(
          (template['inbounds'] as List<dynamic>)
              .cast<Map<String, dynamic>>()
              .firstWhere((e) => e['type'] == 'tun'),
        )..['tag'] = 'tun-a';

        final merged = await mergeAndRead();
        final tun = tunOf(merged);
        expect(
          tun.keys.toSet(),
          expected.keys.toSet(),
          reason: 'tun 入站除 tag 外的订阅字段应全部不进生效配置',
        );
        for (final key in [
          'iproute2_rule_index',
          'iproute2_table_index',
          'auto_redirect',
          'auto_redirect_input_mark',
          'route_exclude_address',
          'include_interface',
          'loopback_address',
          'udp_timeout',
          'bind_interface',
        ]) {
          expect(tun.containsKey(key), isFalse, reason: '订阅给的 $key 不应进生效配置');
        }
        expect(tun, expected, reason: 'tun 入站的取值应与插件模板相同');
        final rules =
            _afterSniff(merged);
        expect(rules.single['inbound'], ['tun-a']);
      });

      test('tun 入站由 App 决定：内核不由系统服务启动的平台原样保留订阅的 tun', () async {
        MergeSingboxConfig.debugKernelRunsAsService = false;
        await profileRepo.addProfile(
          entry: _entryOf('带主机路由参数的订阅'),
          configJson: subscriptionWithTun,
        );
        final merged = await mergeAndRead();
        final tun = tunOf(merged);
        expect(tun['iproute2_rule_index'], 100);
        expect(tun['iproute2_table_index'], 254);
        expect(tun['auto_redirect'], isTrue);
        expect(tun['route_exclude_address'], ['192.0.2.0/24']);
        expect(tun['auto_route'], isFalse);
        expect(tun['mtu'], 9000);
      });

      test('订阅自己写了 tun：不加入站，路由只补上识别域名和按网卡出去', () async {
        await profileRepo.addProfile(
          entry: _entryOf('带 tun 的订阅'),
          configJson: _subscription(
            outbounds: [
              {'type': 'direct', 'tag': 'direct'},
            ],
          ),
        );
        for (final service in [true, false]) {
          MergeSingboxConfig.debugKernelRunsAsService = service;
          final merged = await mergeAndRead();
          expect((merged['inbounds'] as List).map((e) => (e as Map)['tag']), ['tun']);
          final route = merged['route'] as Map<String, dynamic>;
          expect(route['rules'], [{'action': 'sniff'}]);
          expect(route['auto_detect_interface'], isTrue);
        }
      });

      // 订阅是给 mixed 入站写的：进来的连接带着域名，规则可能按它的 tag 匹配，DNS 段可能是空的
      group('订阅没有写 tun，用 Tun 模式：补上插件模板的 tun，流量不会不出声地直连', () {
        Future<Map<String, dynamic>> mergeWith({
          List<Map<String, dynamic>> inbounds = const [
            {'type': 'mixed', 'tag': 'mixed-in'},
          ],
          Map<String, dynamic> dns = const {},
          List<Map<String, dynamic>> rules = const [],
          bool service = true,
        }) async {
          MergeSingboxConfig.debugKernelRunsAsService = service;
          final id = await profileRepo.addProfile(
            entry: _entryOf('没有 tun 的订阅'),
            configJson: jsonEncode({
              'dns': dns,
              'inbounds': inbounds,
              'outbounds': [
                {'type': 'selector', 'tag': 'proxy', 'outbounds': ['node-a']},
                {'type': 'socks', 'tag': 'node-a', 'server': 'example.com', 'server_port': 1080},
                {'type': 'direct', 'tag': 'lan'},
              ],
              'route': {'rules': rules, 'final': 'proxy'},
            }),
          );
          await profileRepo.selectProfile(id);
          return mergeAndRead();
        }

        List<Map<String, dynamic>> rulesOf(Map<String, dynamic> merged) =>
            ((merged['route'] as Map)['rules'] as List).cast<Map<String, dynamic>>();

        for (final service in [true, false]) {
          test('只认 mixed 入站的规则，对 tun 也生效；从本地端口进来的照旧（系统服务启动内核：$service）', () async {
            final merged = await mergeWith(
              service: service,
              rules: [
                {'inbound': 'mixed-in', 'action': 'route', 'outbound': 'proxy'},
                {
                  'type': 'logical',
                  'mode': 'and',
                  'rules': [
                    {'inbound': ['mixed-in']},
                    {'port': [443]},
                  ],
                  'action': 'route',
                  'outbound': 'proxy',
                },
                {'inbound': 'dns-in', 'action': 'hijack-dns'},
              ],
            );
            final String tag = tunOf(merged)['tag'];
            expect(tunOf(merged)['auto_route'], isTrue);
            final tags = [for (final inbound in merged['inbounds'] as List) (inbound as Map)['tag']];
            expect(tags, [tag, 'mixed-in']);
            final [single, nested, dnsIn] = rulesOf(merged).sublist(rulesOf(merged).length - 3);
            expect(single['inbound'], ['mixed-in', tag]);
            expect((nested['rules'] as List).first, {'inbound': ['mixed-in', tag]});
            expect(dnsIn['inbound'], 'dns-in', reason: '别的入站不是代理的入口，流量不能都当成 DNS 查询');
            expect((merged['route'] as Map)['auto_detect_interface'], isTrue, reason: '不设的话连节点的流量会绕回 tun');
          });
        }

        test('系统代理模式：不补 tun，路由和 DNS 也不动', () async {
          CsSettingsStorage().proxyMode = ProxyMode.systemProxy;
          final merged = await mergeWith();
          expect((merged['inbounds'] as List).map((e) => (e as Map)['type']), ['mixed']);
          expect((merged['route'] as Map)['rules'], isEmpty);
          expect(merged['dns'], isEmpty);
        });

        test('一个入站都没有：也补上', () async {
          final merged = await mergeWith(inbounds: const []);
          expect((merged['inbounds'] as List).map((e) => (e as Map)['type']), ['tun']);
        });

        test('先识别域名，再看用户加的规则，DNS 查询由内核回答，局域网直连，然后才是订阅的规则', () async {
          final own = {'domain_suffix': ['example.net'], 'action': 'route', 'outbound': 'proxy'};
          await ruleRepo.add(profileId: null, target: 'match', ruleType: 'domain', value: 'user.example.com');
          final rules = rulesOf(await mergeWith(rules: [own]));
          expect(rules, hasLength(5));
          // 对全部连接都识别：订阅自己写的可能只对某个入站，或者排在按域名的规则后面
          expect(rules[0], {'action': 'sniff'});
          expect(rules[1]['domain'], ['user.example.com']);
          expect(rules[2], {'protocol': ['dns'], 'action': 'hijack-dns'});
          expect(rules[3], {'ip_is_private': true, 'action': 'route', 'outbound': 'lan'});
          expect(rules[4], own);
        });

        test('域名交给节点解析：App 查到的是 fakeip，不是本地 DNS 给的地址', () async {
          final merged = await mergeWith();
          expect(merged['dns'], {
            // 默认的 DNS 服务器不能是 fakeip
            'servers': [
              {'type': 'local', 'tag': 'app-local'},
              {'type': 'fakeip', 'tag': 'app-fakeip', 'inet4_range': '198.18.0.0/15', 'inet6_range': 'fc00::/18'},
            ],
            'rules': [
              {'query_type': ['HTTPS', 'SVCB'], 'action': 'predefined', 'rcode': 'NOERROR'},
              {'domain_suffix': ['lan', 'local'], 'action': 'route', 'server': 'app-local'},
              {'query_type': ['A', 'AAAA'], 'action': 'route', 'server': 'app-fakeip'},
            ],
          });
          final cache = (merged['experimental'] as Map)['cache_file'] as Map;
          expect(cache['enabled'], isTrue);
          expect(cache['store_fakeip'], isTrue, reason: '重连以后系统还缓存着上一次的 fakeip');
        });

        test('订阅写了 DNS：服务器都留着，节点的地址用系统的 DNS 查，不经过节点；规则不留，内核会拒收', () async {
          final merged = await mergeWith(
            dns: {
              'servers': [
                {'type': 'https', 'tag': 'far', 'server': '192.0.2.1', 'detour': 'proxy'},
                {'type': 'hosts', 'tag': 'near'},
              ],
              'rules': [
                {'ip_is_private': true, 'action': 'route', 'server': 'near'},
                {'domain': ['example.com'], 'action': 'route', 'server': 'near', 'strategy': 'ipv4_only'},
              ],
              'final': 'far',
            },
          );
          final dns = merged['dns'] as Map;
          expect((dns['servers'] as List).map((e) => (e as Map)['tag']), ['far', 'near', 'app-local', 'app-fakeip']);
          expect(dns['final'], 'far');
          expect((merged['route'] as Map)['default_domain_resolver'], 'app-local');
          expect(jsonEncode(dns['rules']), isNot(anyOf(contains('ip_is_private'), contains('strategy'))));
        });

        test('订阅自己写了 fakeip：不再加一个，只补上查节点地址用的', () async {
          final dns = {
            'servers': [
              {'type': 'local', 'tag': 'own'},
              {'type': 'fakeip', 'tag': 'fake', 'inet4_range': '198.18.0.0/15'},
            ],
          };
          final merged = await mergeWith(dns: dns);
          expect((merged['dns'] as Map)['servers'], [...dns['servers']!, {'type': 'local', 'tag': 'app-local'}]);
          expect((merged['route'] as Map)['default_domain_resolver'], 'app-local');
          expect(((merged['experimental'] as Map)['cache_file'] as Map)['store_fakeip'], isTrue);
        });
      });
    });

    group('读取插件模板的 tun', () {
      /// 让模板资产读取返回 [content]；为 null 时读取失败。
      /// rootBundle 会缓存读过的结果，替换前后都清掉模板的缓存。
      void replaceTemplate(String? content) {
        rootBundle.evict(FlutterSingBoxConstants.templateConfig);
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMessageHandler('flutter/assets', (message) async {
          if (content == null) return null;
          final bytes = utf8.encode(content);
          return ByteData.sublistView(bytes);
        });
      }

      tearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMessageHandler('flutter/assets', null);
        rootBundle.evict(FlutterSingBoxConstants.templateConfig);
      });

      test('读取插件模板的 tun：模板里没有 tun 入站时，带 tun 的订阅合并失败、不写生效配置', () async {
        final template = jsonDecode(
          await rootBundle.loadString(FlutterSingBoxConstants.templateConfig),
        ) as Map<String, dynamic>;
        template['inbounds'] = [
          for (final inbound in template['inbounds'] as List<dynamic>)
            if ((inbound as Map)['type'] != 'tun') inbound,
        ];
        replaceTemplate(jsonEncode(template));
        await profileRepo.addProfile(
          entry: _entryOf('带 tun 的订阅'),
          configJson: _subscription(
            inbounds: [
              {'type': 'tun', 'tag': 'tun-a', 'address': ['198.51.100.1/30']},
              {'type': 'mixed', 'tag': 'mixed'},
            ],
            outbounds: [
              {'type': 'direct', 'tag': 'direct'},
            ],
          ),
        );

        await expectLater(
          MergeSingboxConfig.merge(),
          throwsA(
            isA<StateError>().having((e) => e.message, 'message', contains('tun 入站')),
          ),
        );
        final file = await CoreStorage().getUsingConfig();
        expect(await file.exists(), isFalse, reason: '合并失败时不写生效配置');
      });
    });

    group('ntp 段与服务端检查', () {
      for (final Object value in [false, ['time.example.com'], 'time.example.com']) {
        test('ntp 段与服务端检查：ntp 为 ${jsonEncode(value)} 时整段不写进生效配置', () async {
          await profileRepo.addProfile(
            entry: _entryOf('ntp 不是对象的订阅'),
            configJson: jsonEncode({
              ...jsonDecode(_subscription(outbounds: [
                {'type': 'direct', 'tag': 'direct'},
              ])) as Map<String, dynamic>,
              'ntp': value,
            }),
          );
          final merged = await mergeAndRead();
          expect(merged.containsKey('ntp'), isFalse);
          expect(_outboundOf(merged, 'direct')?['type'], 'direct');
        });
      }

      test('ntp 段与服务端检查：只留小写 ASCII 键，write_to_system 的各种写法都去掉', () async {
        await profileRepo.addProfile(
          entry: _entryOf('ntp 键名不规范的订阅'),
          configJson: jsonEncode({
            ...jsonDecode(_subscription(outbounds: [
              {'type': 'direct', 'tag': 'direct'},
            ])) as Map<String, dynamic>,
            'ntp': {
              'enabled': true,
              'Server': 'time.example.com',
              'server_port': 123,
              'interval': '30m',
              'write_to_system': true,
              'Write_To_ſystem': true,
            },
          }),
        );
        final merged = await mergeAndRead();
        expect(
          merged['ntp'],
          {'enabled': true, 'server_port': 123, 'interval': '30m'},
        );
      });
    });

    group('netns、protect_path 的键名变体', () {
      test('netns、protect_path 的键名变体：大小写与 ſ 变体都去掉', () async {
        await profileRepo.addProfile(
          entry: _entryOf('带键名变体的订阅'),
          configJson: jsonEncode({
            ...jsonDecode(_subscription(outbounds: [
              {'type': 'direct', 'tag': 'direct'},
            ])) as Map<String, dynamic>,
            'http_clients': [
              {'tag': 'default', 'netnſ': 'ns-a', 'protect_path': '/tmp/example.sock'},
              {'tag': 'other', 'PROTECT_PATH': '/tmp/example.sock', 'NETNſ': 'ns-a'},
            ],
          }),
        );
        final merged = await mergeAndRead();
        expect(merged['http_clients'], [
          {'tag': 'default'},
          {'tag': 'other'},
        ]);
      });

      test('netns、protect_path 的键名变体：其余键原样保留，只有大小写不同的请求头也保留', () async {
        final headers = {'X-A': '1', 'x-b': '2'};
        await profileRepo.addProfile(
          entry: _entryOf('其余键原样保留的订阅'),
          configJson: jsonEncode({
            ...jsonDecode(_subscription(outbounds: [
              {'type': 'direct', 'tag': 'direct'},
            ])) as Map<String, dynamic>,
            'http_clients': [
              {'tag': 'default', 'headers': headers},
            ],
          }),
        );
        final merged = await mergeAndRead();
        expect(merged['http_clients'], [
          {'tag': 'default', 'headers': headers},
        ]);
      });
    });
  });
}
