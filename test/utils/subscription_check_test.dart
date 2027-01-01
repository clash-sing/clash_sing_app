import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:clash_sing_app/src/utils/tun_stack.dart';
import 'package:drift/native.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_sing_box/flutter_sing_box_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_path_provider.dart';
import '../helpers/noop_flutter_sing_box.dart';

/// 顶替内核：记下交给它检查的配置，返回事先定好的结果。
class _Kernel extends FlutterSingBoxPlatform {
  final List<Map<String, dynamic>> checked = [];
  ConfigCheckResult Function(Map<String, dynamic> config) answer = (_) => const ConfigCheckPassed();

  @override
  bool get canCheckConfig => true;

  @override
  Future<ConfigCheckResult> checkConfig(Uint8List config, {required Duration timeout}) async {
    checked.add(jsonDecode(utf8.decode(config)) as Map<String, dynamic>);
    return answer(checked.last);
  }
}

Map<String, dynamic> _node(String tag) => {
  'type': 'socks',
  'tag': tag,
  'server': 'example.com',
  'server_port': 1080,
};

Map<String, dynamic> _config([Map<String, dynamic> extra = const {}]) => {
  'dns': <String, dynamic>{},
  'inbounds': [
    {'type': 'tun', 'tag': 'tun', 'address': ['172.18.0.1/30'], 'stack': 'system'},
    {'type': 'mixed', 'tag': 'mixed', 'listen': '0.0.0.0', 'listen_port': 1234},
  ],
  'outbounds': [
    {
      'type': 'selector',
      'tag': 'proxy',
      'outbounds': ['auto', 'node-a', 'node-b'],
    },
    {'type': 'urltest', 'tag': 'auto', 'outbounds': ['node-a', 'node-b'], 'url': 'https://example.com/old'},
    _node('node-a'),
    _node('node-b'),
    {'type': 'direct', 'tag': 'direct'},
  ],
  'route': {
    'rules': [
      // 多余的动作参数：连接时会去掉，不去掉内核会拒收整份配置
      {'domain': ['example.org'], 'action': 'reject', 'outbound': 'proxy'},
    ],
    'final': 'proxy',
  },
  ...extra,
};

void main() {
  late AppDatabase db;
  late Directory dir;
  late ProfileRepository repo;
  late _Kernel kernel;
  final realPlatform = FlutterSingBoxPlatform.instance;

  setUp(() async {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    resetDownloadPolicyChain();
    KernelCheck.resetForTest();
    dir = await Directory.systemTemp.createTemp('subscription_check_test');
    mockPathProviderChannel(dir.path);
    db = AppDatabase(NativeDatabase.memory());
    repo = ProfileRepository(db: db, pathOf: testProfilePathOf(dir.path));
    final rules = AppendRuleRepository(db: db);
    await repo.ready;
    await rules.ready;
    sl.registerSingleton<ProfileRepository>(repo);
    sl.registerSingleton<AppendRuleRepository>(rules);
    sl.registerLazySingleton<VpnBloc>(() => VpnBloc(singBox: NoopFlutterSingBox()));
    sl.registerLazySingleton<ProfileCubit>(ProfileCubit.new);
    sl.registerLazySingleton<SubsCubit>(SubsCubit.new);
    sl.registerLazySingleton<SubscriptionItemCubit>(SubscriptionItemCubit.new);
    FlutterSingBoxPlatform.instance = kernel = _Kernel();
    MergeSingboxConfig.debugKernelRunsAsService = true;
  });

  tearDown(() async {
    FlutterSingBoxPlatform.instance = realPlatform;
    MergeSingboxConfig.debugKernelRunsAsService = null;
    debugResolveTunStack = null;
    sl.reset();
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<SaveResult> add(Object config) async {
    final file = File('${dir.path}/source.json');
    await file.writeAsString(jsonEncode(config));
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);
    cubit
      ..updateName('示例订阅')
      ..updateLink(file.uri.toString());
    return cubit.saveSubscription();
  }

  group('检查的是连接时内核拿到的那一份', () {
    final subscriptions = {
      '普通的': _config(),
      '带日志文件、监听地址、额外的段': _config({
        'log': {'level': 'info', 'output': 'extra/box.log'},
        'ntp': {'enabled': true, 'server': 'time.example.com', 'write_to_system': true},
        'services': [
          {'type': 'example-service', 'tag': 'svc-a'},
        ],
        'endpoints': [
          {'type': 'example-endpoint', 'tag': 'ep-a'},
        ],
        'experimental': {
          'cache_file': {'enabled': true, 'path': 'extra/cache.db'},
        },
      }),
    };
    for (final asService in [true, false]) {
      for (final stack in [null, 'gvisor']) {
        for (final MapEntry(key: name, value: config) in subscriptions.entries) {
          test('$name（系统服务启动内核：$asService，协议栈：$stack）', () async {
            MergeSingboxConfig.debugKernelRunsAsService = asService;
            debugResolveTunStack = () async => stack;
            expect((await add(config)).isSuccess, isTrue);

            await MergeSingboxConfig.merge();
            final used =
                jsonDecode(await (await CoreStorage().getUsingConfig()).readAsString()) as Map<String, dynamic>;
            // 端口是 App 的设置，tun 的 interface_name 在 Windows、Linux 上由 App 写成固定值，
            // 缓存的 cache_id 在订阅没开缓存时由 App 按订阅写上，都不是订阅的内容
            Map<String, dynamic> withoutAppFields(Map<String, dynamic> config) {
              final copy = jsonDecode(jsonEncode(config)) as Map<String, dynamic>;
              for (final inbound in copy['inbounds'] as List) {
                (inbound as Map).remove('listen_port');
                if (inbound['type'] == 'tun') inbound.remove('interface_name');
              }
              ((copy['experimental'] as Map)['clash_api'] as Map).remove('external_controller');
              ((copy['experimental'] as Map)['cache_file'] as Map?)?.remove('cache_id');
              return copy;
            }

            expect(withoutAppFields(kernel.checked.single), withoutAppFields(used));
          });
        }
      }
    }
  });

  test('App 会换掉的几项写错了也不算订阅的错：不交给内核', () async {
    MergeSingboxConfig.debugKernelRunsAsService = false;
    SettingsStorage().logLevel = LogLevel.warn;
    final config = _config({
      'log': {'level': 'no-such-level'},
      'experimental': {
        // external_ui 是本机目录，原样留着整份会跳过检查
        'clash_api': {'external_controller': 'bad', 'external_ui': '/tmp/ui'},
      },
    });
    expect((await add(config)).isSuccess, isTrue);

    final text = jsonEncode(kernel.checked.single);
    for (final gone in ['no-such-level', 'external_ui', '"bad"', 'https://example.com/old']) {
      expect(text, isNot(contains(gone)));
    }
  });

  test('安卓启动内核时会改掉第一个 tun 的 auto_redirect：检查时也按关着算', () async {
    MergeSingboxConfig.debugKernelRunsAsService = false;
    final tun = {'type': 'tun', 'tag': 'tun', 'address': ['172.18.0.1/30'], 'auto_redirect': true};
    expect((await add(_config({'inbounds': [tun]}))).isSuccess, isTrue);
    final inbounds = kernel.checked.single['inbounds'] as List;
    expect(inbounds.map((i) => (i as Map)['auto_redirect']), everyElement(isNot(true)));
  });

  test('用户自己的规则不参加检查', () async {
    await sl<AppendRuleRepository>().add(
      profileId: null,
      ruleType: 'domain',
      value: 'mine.example.com',
      target: 'direct',
    );
    expect((await add(_config())).isSuccess, isTrue);
    expect(jsonEncode(kernel.checked.single), isNot(contains('mine.example.com')));
  });

  group('内核拒收', () {
    ConfigCheckResult refused(_) => const ConfigCheckRefused(
      'FATAL[0000] initialize router: secret-from-subscription',
    );

    test('添加：不保存，说是订阅的配置有错', () async {
      kernel.answer = refused;
      final result = await add(_config());
      expect(result.isSuccess, isFalse);
      expect(result.failure, SyncFailure.configRejected);
      expect('${result.errorMsg}', isNot(contains('secret')));
      expect(repo.getProfiles(), isEmpty);
    });

    test('更新：存着的配置一个字节都不变', () async {
      expect((await add(_config())).isSuccess, isTrue);
      final id = repo.getProfiles().single.id;
      final saved = File(testProfilePath(dir.path, id));
      final before = await saved.readAsBytes();

      await File('${dir.path}/source.json').writeAsString(jsonEncode(_config({'log': {'level': 'debug'}})));
      kernel.answer = refused;
      final items = sl<SubscriptionItemCubit>();
      expect(await items.sync(id, silent: true), isFalse);

      expect(kernel.checked, hasLength(2));
      expect(await saved.readAsBytes(), before);
      expect(items.state.entryOf(id)?.failure, SyncFailure.configRejected);
    });

    group('更新后选着的节点配置有错、分组第一位是直连', () {
      ConfigCheckResult refuseB(Map<String, dynamic> config) {
        final index = (config['outbounds'] as List).indexWhere((o) => (o as Map)['tag'] == 'node-b');
        return index < 0
            ? const ConfigCheckPassed()
            : ConfigCheckRefused('FATAL[0000] initialize outbound[$index]: TLS required');
      }

      // 两个节点写得一样时会一起跳过
      Map<String, dynamic> directFirst({String user = 'u'}) {
        final config = _config();
        final outbounds = config['outbounds'] as List;
        (outbounds[0] as Map)['outbounds'] = ['direct', 'node-a', 'node-b'];
        (outbounds[3] as Map)['username'] = user;
        return config;
      }

      late int id;
      late File saved;
      File source() => File('${dir.path}/source.json');
      setUp(() async {
        expect((await add(directFirst())).isSuccess, isTrue);
        id = repo.getProfiles().single.id;
        saved = File(testProfilePath(dir.path, id));
        kernel.answer = refuseB;
        await source().writeAsString(jsonEncode(directFirst(user: 'changed')));
      });

      test('不保存，照提示换一个节点以后能更新，换的节点还在分组里', () async {
        final before = await saved.readAsBytes();
        final items = sl<SubscriptionItemCubit>();
        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'node-b'});
        expect(await items.sync(id, silent: true), isFalse);
        expect(await saved.readAsBytes(), before);
        expect(items.state.entryOf(id)?.failure, SyncFailure.selectedNodeRejected);
        expect(items.state.entryOf(id)?.failureNodes, ['proxy']);

        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'node-a'});
        expect(await items.sync(id, silent: true), isTrue);
        final outbounds = (jsonDecode(await saved.readAsString()) as Map)['outbounds'] as List;
        expect((outbounds.first as Map)['outbounds'], ['direct', 'node-a']);
        expect(items.state.entryOf(id)?.failure, isNull);
        expect(items.state.entryOf(id)?.skipped.map((s) => s.tag), ['node-b']);
      });

      test('本来就选着直连，或记的是别的订阅的选择：照常更新', () async {
        final items = sl<SubscriptionItemCubit>();
        SettingsStorage().rememberSelectedOutbounds(id, {'proxy': 'direct'});
        expect(await items.sync(id, silent: true), isTrue);

        await source().writeAsString(jsonEncode(directFirst(user: 'again')));
        SettingsStorage().rememberSelectedOutbounds(id + 1, {'proxy': 'node-b'});
        expect(await items.sync(id, silent: true), isTrue);
      });
    });

    test('指明了一个节点：跳过它，其余照常保存', () async {
      kernel.answer = (config) => (config['outbounds'] as List).any((o) => (o as Map)['tag'] == 'node-b')
          ? const ConfigCheckRefused('FATAL[0000] initialize outbound[3]: TLS required')
          : const ConfigCheckPassed();
      // 两个节点写得一样时会一起跳过
      final config = _config();
      ((config['outbounds'] as List)[3] as Map)['username'] = 'u';
      expect((await add(config)).isSuccess, isTrue);

      final id = repo.getProfiles().single.id;
      final saved = await File(testProfilePath(dir.path, id)).readAsString();
      expect(saved, contains('node-a'));
      expect(saved, isNot(contains('node-b')));
      final items = sl<SubscriptionItemCubit>();
      await items.ensureLoaded(id);
      expect(items.state.entryOf(id)?.skipped.map((s) => s.tag), ['node-b']);
    });
  });

  // Windows、Linux 的内核用不了 WireGuard 等，连接时去掉：一个能用的节点都不剩时，连上也上不了网
  group('系统服务启动内核时，去掉用不了的以后', () {
    Map<String, dynamic> config(List<Map<String, dynamic>> nodes, {bool wireguard = false}) => _config({
      'outbounds': [
        {
          'type': 'selector',
          'tag': 'proxy',
          'outbounds': [for (final node in nodes) node['tag'], if (wireguard) 'wg'],
        },
        ...nodes,
      ],
      if (wireguard)
        'endpoints': [
          {'type': 'wireguard', 'tag': 'wg', 'address': ['172.16.0.2/32'], 'private_key': '', 'peers': <Object>[]},
        ],
    });
    const direct = {'type': 'direct', 'tag': 'direct'};

    for (final (name, nodes) in [
      ('整份都用不了', <Map<String, dynamic>>[]),
      ('只剩直连', [direct]),
    ]) {
      test('$name：添加时不保存，说没有能用的节点', () async {
        final result = await add(config(nodes, wireguard: true));
        expect(result.isSuccess, isFalse);
        expect(result.failure, SyncFailure.noUsableNodes);
        expect(repo.getProfiles(), isEmpty);
      });

      test('$name：更新时留着原来的内容', () async {
        expect((await add(_config())).isSuccess, isTrue);
        final id = repo.getProfiles().single.id;
        final saved = File(testProfilePath(dir.path, id));
        final before = await saved.readAsBytes();
        await File('${dir.path}/source.json').writeAsString(jsonEncode(config(nodes, wireguard: true)));
        final items = sl<SubscriptionItemCubit>();
        expect(await items.sync(id, silent: true), isFalse);
        expect(items.state.entryOf(id)?.failure, SyncFailure.noUsableNodes);
        expect(await saved.readAsBytes(), before);
      });

      test('$name：安卓的内核能用，照常保存', () async {
        MergeSingboxConfig.debugKernelRunsAsService = false;
        expect((await add(config(nodes, wireguard: true))).isSuccess, isTrue);
      });
    }

    // 安卓的内核能用 WireGuard：跳过了别的坏节点，也还有它
    test('安卓：另有一个节点配置有错，剩下 WireGuard：照常保存', () async {
      MergeSingboxConfig.debugKernelRunsAsService = false;
      final bad = {
        'type': 'shadowsocks',
        'tag': 'bad',
        'server': 'example.com',
        'server_port': 8388,
        'method': 'example',
        'password': 'example',
      };
      final result = await add(config([bad], wireguard: true));
      expect(result.failure, isNull);
      expect(repo.getProfiles(), hasLength(1));
    });

    test('还有一个能用的节点，或者订阅本来就只有直连：照常保存', () async {
      expect((await add(config([_node('node-a')], wireguard: true))).isSuccess, isTrue);
      expect((await add(config([direct]))).isSuccess, isTrue);
    });
  });

  test('检查没有做完：照常保存', () async {
    kernel.answer = (_) => const ConfigCheckIncomplete('timeout');
    expect((await add(_config())).isSuccess, isTrue);
    expect(repo.getProfiles(), hasLength(1));
  });
}
