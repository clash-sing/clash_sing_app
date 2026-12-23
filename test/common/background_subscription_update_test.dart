import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/common/background_subscription_update.dart';
import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_path_provider.dart';
import '../helpers/noop_flutter_sing_box.dart';

Map<String, dynamic> _config(String node) => {
      'dns': <String, dynamic>{},
      'inbounds': <dynamic>[],
      'outbounds': [
        {'type': 'selector', 'tag': 'proxy', 'outbounds': [node]},
        {'type': 'block', 'tag': node},
      ],
      'route': <String, dynamic>{},
    };

/// 记下重载那一刻生效配置里的内容：内核重载时读的就是这个文件。
class _KernelSpy extends NoopFlutterSingBox {
  final List<String> configAtReload = [];
  Object? error;
  void Function()? onReload;

  @override
  Future<void> serviceReload() async {
    onReload?.call();
    if (error != null) throw error!;
    configAtReload.add(await (await CoreStorage().getUsingConfig()).readAsString());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late Directory tmpDir;
  late ProfileRepository repo;
  late _KernelSpy kernel;
  late Future<SubscriptionFetchResult> Function(ProfileEntry) fetcher;
  final now = DateTime(2026, 11, 11, 12);

  setUp(() async {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    tmpDir = await Directory.systemTemp.createTemp('background_update_test');
    mockPathProviderChannel(tmpDir.path);
    db = AppDatabase(NativeDatabase.memory());
    repo = ProfileRepository(db: db, pathOf: testProfilePathOf(tmpDir.path));
    await repo.ready;
    kernel = _KernelSpy();
    fetcher = (p) async => _fetched(p, 'node-b', now);
    // 和后台入口用同一份装配，再换掉碰平台的几样
    initDependencies();
    sl.allowReassignment = true;
    sl.registerSingleton<ProfileRepository>(repo);
    final rules = AppendRuleRepository(db: db);
    await rules.ready;
    sl.registerSingleton<AppendRuleRepository>(rules);
    sl.registerSingleton<FlutterSingBox>(kernel);
    sl.registerLazySingleton<SubscriptionItemCubit>(() => SubscriptionItemCubit(fetcher: (p) => fetcher(p)));
  });

  tearDown(() async {
    await sl.reset();
    sl.allowReassignment = false;
    await db.close();
    await tmpDir.delete(recursive: true);
  });

  Future<int> add({
    String node = 'node-a',
    int? interval = 60,
    DateTime? lastUpdated,
    String url = 'https://example.com/sub',
  }) =>
      repo.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: '示例订阅',
          url: url,
          autoUpdateInterval: interval,
          lastUpdated: lastUpdated ?? now.subtract(const Duration(hours: 2)),
        ),
        configJson: jsonEncode(SingBox.fromJson(_config(node)).toJson()),
      );

  SubscriptionAutoUpdater updater() => SubscriptionAutoUpdater(now: () => now);

  test('内容变了：写好新配置以后重载内核，重载时读到的是新节点', () async {
    await add();
    final next = await updateDueInBackground(updater());

    expect(kernel.configAtReload, hasLength(1));
    expect(kernel.configAtReload.single, contains('node-b'));
    expect(kernel.configAtReload.single, isNot(contains('node-a')));
    expect(next, now.add(const Duration(hours: 1)));
  });

  test('内容没变：不重载，不断开正在用的连接', () async {
    await add(node: 'node-b');
    await updateDueInBackground(updater());
    expect(kernel.configAtReload, isEmpty);
  });

  test('上一轮换了内容、这一轮没变：这一轮不重载', () async {
    await add();
    await updateDueInBackground(updater());
    final later = now.add(const Duration(hours: 2));
    await updateDueInBackground(SubscriptionAutoUpdater(now: () => later));
    expect(kernel.configAtReload, hasLength(1));
  });

  test('没有到期的：不下载，也不重载', () async {
    var fetched = 0;
    fetcher = (p) async {
      fetched++;
      return _fetched(p, 'node-b', now);
    };
    await add(lastUpdated: now.subtract(const Duration(minutes: 50)));
    final next = await updateDueInBackground(updater());
    expect(fetched, 0);
    expect(kernel.configAtReload, isEmpty);
    expect(next, now.add(const Duration(minutes: 10)));
  });

  test('下载失败：不抛出，照样给出下一次的时间', () async {
    await add();
    fetcher = (p) async => throw const SocketException('offline');
    expect(await updateDueInBackground(updater()), now.add(const Duration(minutes: 5)));
    expect(kernel.configAtReload, isEmpty);
  });

  test('内核这时已经停了：不抛出，照样给出下一次的时间', () async {
    await add();
    kernel.error = PlatformException(code: 'SERVICE_RELOAD_FAILED');
    expect(await updateDueInBackground(updater()), now.add(const Duration(hours: 1)));
  });

  group('两个订阅（第一个是选中的）', () {
    const otherUrl = 'https://example.com/other';

    test('选中的放在最后更新，哪怕它最早到期；更新完重载一次，这时没有别的下载', () async {
      await add(lastUpdated: now.subtract(const Duration(hours: 3)));
      await add(url: otherUrl, node: 'node-c');
      final steps = <String>[];
      fetcher = (p) async {
        steps.add(p.url);
        return _fetched(p, p.url == otherUrl ? 'node-d' : 'node-b', now);
      };
      kernel.onReload = () => steps.add('重载');
      final next = await updateDueInBackground(updater());

      expect(steps, [otherUrl, 'https://example.com/sub', '重载']);
      expect(kernel.configAtReload.single, contains('node-b'));
      expect(next, now.add(const Duration(hours: 1)));
    });

    test('只有没选中的到期：更新它，不重载', () async {
      await add(lastUpdated: now.subtract(const Duration(minutes: 10)));
      final other = await add(url: otherUrl, node: 'node-c');
      await updateDueInBackground(updater());

      expect(repo.getProfile(other)!.lastUpdated, now);
      expect(kernel.configAtReload, isEmpty);
    });
  });

  group('交给系统任务', () {
    const channel = MethodChannel('com.cs.clash_sing_app/subscription_update');
    late List<MethodCall> calls;
    setUp(() {
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) async {
        calls.add(c);
        return null;
      });
    });
    tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    test('排在到期之后 3 分钟：界面还在时由界面先更新', () async {
      await scheduleBackgroundUpdate(now.add(const Duration(minutes: 20)), now: now);
      expect(calls.single.method, 'schedule');
      expect(calls.single.arguments, const Duration(minutes: 23).inMilliseconds);
    });

    test('没有要更新的：取消', () async {
      await scheduleBackgroundUpdate(null, now: now);
      expect(calls.single.arguments, isNull);
    });
  });
}

SubscriptionFetchResult _fetched(ProfileEntry p, String node, DateTime at) => SubscriptionFetchResult(
      singBox: SingBox.fromJson(_config(node)),
      outboundsCount: 1,
      lastUpdated: at.millisecondsSinceEpoch,
      webPageUrl: '',
      subscribeUrl: p.url,
      name: p.name,
      isLocalFile: false,
      userInfo: null,
      skippedOutbounds: const [],
    );
