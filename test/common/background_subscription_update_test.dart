import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/background_subscription_update.dart';
import 'package:clash_sing_app/src/common/subscription_auto_updater.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_path_provider.dart';
import '../helpers/noop_flutter_sing_box.dart';
import '../helpers/recording_vpn_bloc.dart';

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

  @override
  Future<void> serviceReload() async {
    if (error != null) throw error!;
    configAtReload.add(await (await CoreStorage().getUsingConfig()).readAsString());
  }
}

/// 进程在订阅写进数据库以后、合并配置之前被结束：[updateProfile] 写完不再返回。
class _KilledAfterSave extends ProfileRepository {
  _KilledAfterSave({super.db, super.pathOf});

  final saved = Completer<void>();

  @override
  Future<void> updateProfile(ProfileEntry entry, {String? configJson}) async {
    await super.updateProfile(entry, configJson: configJson);
    saved.complete();
    return Completer<void>().future;
  }
}

/// 合并配置读到附加规则时调用 [onMerging]：这时合并还没有写完。
class _MergeHook extends AppendRuleRepository {
  _MergeHook({super.db});

  void Function()? onMerging;

  @override
  List<AppendRuleEntry> effectiveRules(int profileId) {
    onMerging?.call();
    return super.effectiveRules(profileId);
  }
}

/// [updateProfile] 等 [go] 完成才写。
class _SlowSave extends ProfileRepository {
  _SlowSave({super.db, super.pathOf});

  final saving = Completer<void>();
  final go = Completer<void>();

  @override
  Future<void> updateProfile(ProfileEntry entry, {String? configJson}) async {
    saving.complete();
    await go.future;
    await super.updateProfile(entry, configJson: configJson);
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

  test('内容变了：只写好新配置，不断开正在用的连接；打开 App 时重载一次，读到的是新节点', () async {
    await add();
    final next = await updateDueInBackground(updater());
    expect(next, now.add(const Duration(hours: 1)));
    expect(kernel.configAtReload, isEmpty, reason: '界面不在，不能断开连接');

    await catchUpWithBackground();
    await catchUpWithBackground();
    expect(kernel.configAtReload, hasLength(1));
    expect(kernel.configAtReload.single, contains('node-b'));
    expect(kernel.configAtReload.single, isNot(contains('node-a')));
  });

  // 连着时，当前订阅的新内容会让内核重启，这时正在下载的那一个会中断。没连着时不会，仍是最旧的先：
  // 当前订阅排在后面的话，接着点连接要先等前面几个
  for (final connected in [true, false]) {
    test('App 打开着时自动更新：${connected ? '连着，当前订阅最后' : '没连着，仍是最旧的先'}', () async {
      final vpn = RecordingVpnBloc();
      addTearDown(vpn.close);
      if (connected) vpn.push(const VpnState(proxyState: ProxyStarted()));
      sl.registerSingleton<VpnBloc>(vpn);
      final current = await add(lastUpdated: now.subtract(const Duration(hours: 3)));
      final other = await add(url: 'https://example.com/other');
      await repo.selectProfile(current);
      final downloads = <int>[];
      fetcher = (p) async {
        downloads.add(p.id);
        return _fetched(p, 'node-b', now);
      };
      await updater().checkDue();
      expect(downloads, connected ? [other, current] : [current, other]);
    });
  }

  test('内容没变：不重载，不断开正在用的连接', () async {
    await add(node: 'node-b');
    await updateDueInBackground(updater());
    await catchUpWithBackground();
    expect(kernel.configAtReload, isEmpty);
  });

  test('后台更新了两轮：打开 App 时重载一次，用最新的内容', () async {
    await add();
    await updateDueInBackground(updater());
    fetcher = (p) async => _fetched(p, 'node-c', now.add(const Duration(hours: 2)));
    await updateDueInBackground(SubscriptionAutoUpdater(now: () => now.add(const Duration(hours: 2))));
    await catchUpWithBackground();
    expect(kernel.configAtReload, [contains('node-c')]);
  });

  test('上一轮换了内容、这一轮没变：打开 App 时照样用上', () async {
    await add();
    await updateDueInBackground(updater());
    await updateDueInBackground(SubscriptionAutoUpdater(now: () => now.add(const Duration(hours: 2))));
    await catchUpWithBackground();
    expect(kernel.configAtReload, [contains('node-b')]);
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

  test('界面进程还在、但不在前台：不重载，回到前台再重载', () async {
    final binding = TestWidgetsFlutterBinding.instance;
    addTearDown(binding.resetInternalState);
    await add();
    await updateDueInBackground(updater());
    binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await catchUpWithBackground();
    expect(kernel.configAtReload, isEmpty);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await catchUpWithBackground();
    expect(kernel.configAtReload, [contains('node-b')]);
  });

  test('合并配置期间退到后台：不重载，回到前台再重载', () async {
    final binding = TestWidgetsFlutterBinding.instance;
    addTearDown(binding.resetInternalState);
    final rules = _MergeHook(db: db);
    await rules.ready;
    sl.registerSingleton<AppendRuleRepository>(rules);
    await add();
    await updateDueInBackground(updater());
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    var merging = 0;
    rules.onMerging = () {
      merging++;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    };
    await catchUpWithBackground();
    expect(merging, 1, reason: '前提：开始合并时还在前台');
    expect(kernel.configAtReload, isEmpty, reason: '合并完时界面已经不在前台，不能断开连接');
    expect(SettingsStorage().backgroundUpdateUnapplied, isTrue, reason: '还没有用上');

    rules.onMerging = null;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await catchUpWithBackground();
    expect(kernel.configAtReload, [contains('node-b')]);
    expect(SettingsStorage().backgroundUpdateUnapplied, isFalse);
  });

  test('打开 App 时内核已经停了：不抛出，之后也不再重载', () async {
    await add();
    await updateDueInBackground(updater());
    kernel.error = PlatformException(code: 'SERVICE_RELOAD_FAILED');
    await catchUpWithBackground();
    kernel.error = null;
    await catchUpWithBackground();
    expect(kernel.configAtReload, isEmpty);
  });

  /// 换成另一个进程：数据库、配置文件和设置还是那一份，内存里的都重新来。
  Future<ProfileRepository> newProcess([ProfileRepository? repository]) async {
    repo = repository ?? ProfileRepository(db: db, pathOf: testProfilePathOf(tmpDir.path));
    await repo.ready;
    sl.registerSingleton<ProfileRepository>(repo);
    sl.registerLazySingleton<ProfileCubit>(() => ProfileCubit());
    sl.registerLazySingleton<SubscriptionItemCubit>(() => SubscriptionItemCubit(fetcher: (p) => fetcher(p)));
    return repo;
  }

  Future<String> usingConfig() async => (await CoreStorage().getUsingConfig()).readAsString();

  /// 后台更新把 node-b 写进数据库以后、合并配置之前被结束。订阅已经加好时传 [id]。
  Future<void> killedAfterSave([int? id]) async {
    if (id == null) await add();
    await MergeSingboxConfig.merge();
    final dying = _KilledAfterSave(db: db, pathOf: testProfilePathOf(tmpDir.path));
    await newProcess(dying);
    unawaited(updateDueInBackground(updater()));
    await dying.saved.future;
    expect(await usingConfig(), contains('node-a'), reason: '前提：生效配置还是旧的');
    expect(kernel.configAtReload, isEmpty);
  }

  group('更新到一半进程被结束', () {
    test('合并配置之前：任务重跑时不重载，打开 App 时用上；只重载一次', () async {
      await killedAfterSave();
      await newProcess();
      await updateDueInBackground(updater());
      expect(kernel.configAtReload, isEmpty);

      await newProcess();
      await catchUpWithBackground();
      await catchUpWithBackground();
      expect(kernel.configAtReload, [contains('node-b')]);
    });

    test('合并配置之前：打开 App 时补做，不用重新下载', () async {
      await killedAfterSave();
      await newProcess();
      var fetched = 0;
      fetcher = (p) async {
        fetched++;
        return _fetched(p, 'node-b', now);
      };
      await catchUpWithBackground();
      expect(kernel.configAtReload, [contains('node-b')]);
      expect(fetched, 0, reason: '不应该再下载');
    });

    test('另一个订阅的文件读不了：打开 App 时照样补做选中的', () async {
      await killedAfterSave();
      await newProcess();
      final broken = await add(url: 'https://example.com/other', node: 'node-c', lastUpdated: now);
      await File(await testProfilePathOf(tmpDir.path)(broken)).writeAsString('{');
      final items = sl<SubscriptionItemCubit>();
      await items.ensureLoaded(broken);
      expect(items.state.entryOf(broken)!.syncStatus, SyncStatus.error, reason: '前提：条目是错误状态');

      await catchUpWithBackground();
      expect(kernel.configAtReload, [contains('node-b')], reason: '选中的要补做');
    });

    test('下载时就被结束：什么都没换，之后不重载', () async {
      await add();
      await MergeSingboxConfig.merge();
      await newProcess();
      final downloading = Completer<void>();
      fetcher = (p) {
        downloading.complete();
        return Completer<SubscriptionFetchResult>().future;
      };
      unawaited(updateDueInBackground(updater()));
      await downloading.future;

      await newProcess();
      await catchUpWithBackground();
      expect(kernel.configAtReload, isEmpty);
    });
  });

  group('通知更新停下（打开 App、系统叫停任务）', () {
    late Completer<Never> stop;
    setUp(() => stop = Completer<Never>());

    test('正在下载：不等下载完，什么都不写，不重载；后面的订阅不再下载', () async {
      final ids = [await add(), await add(url: 'https://example.com/other', node: 'node-c')];
      final urls = <String>[];
      final downloading = Completer<void>();
      fetcher = (p) {
        urls.add(p.url);
        downloading.complete();
        return Completer<SubscriptionFetchResult>().future;
      };
      final done = updateDueInBackground(updater(), stop: stop);
      await downloading.future;
      stop.completeError(const BackgroundUpdateStopped());
      await done;

      expect(urls, hasLength(1));
      for (final id in ids) {
        expect(repo.getProfile(id)!.lastUpdated, now.subtract(const Duration(hours: 2)));
      }
      expect(kernel.configAtReload, isEmpty);
    });

    test('已经下载完、正在写：写完、合并好配置，才算停下', () async {
      final id = await add();
      final slow = _SlowSave(db: db, pathOf: testProfilePathOf(tmpDir.path));
      await newProcess(slow);
      final done = updateDueInBackground(updater(), stop: stop);
      await slow.saving.future;
      stop.completeError(const BackgroundUpdateStopped());
      await pumpEventQueue();
      slow.go.complete();
      await done;

      expect(repo.getProfile(id)!.lastUpdated, now);
      expect(await usingConfig(), contains('node-b'));
    });
  });

  group('回到一直没被结束的界面', () {
    /// 界面进程里的一份订阅，加载好；之后换到另一个进程去更新，再换回来。
    Future<(ProfileRepository, SubscriptionItemCubit)> uiWith(int id) async {
      final ui = (await newProcess(), sl<SubscriptionItemCubit>());
      await ui.$2.ensureLoaded(id);
      return ui;
    }

    void backTo((ProfileRepository, SubscriptionItemCubit) ui) {
      sl.registerSingleton<ProfileRepository>(ui.$1);
      sl.registerSingleton<SubscriptionItemCubit>(ui.$2);
    }

    test('后台更新过：马上显示新的更新时间和节点，内核用上新内容，不重新下载', () async {
      final id = await add();
      final ui = await uiWith(id);
      await newProcess();
      await updateDueInBackground(updater());

      backTo(ui);
      var fetched = 0;
      fetcher = (p) async {
        fetched++;
        return _fetched(p, 'node-b', now);
      };
      await catchUpWithBackground();
      await SubscriptionAutoUpdater(now: () => now).checkDue();
      expect(fetched, 0, reason: '不应该再下载');

      expect(ui.$1.getProfile(id)!.lastUpdated, now);
      final item = ui.$2.state.entryOf(id)!;
      expect(item.profile!.lastUpdated, now);
      expect(jsonEncode(item.singBox!.toJson()), contains('node-b'));
      expect(kernel.configAtReload, [contains('node-b')]);
    });

    test('离开前更新失败、后台更新成功：「更新失败」那一行去掉', () async {
      final id = await add();
      final ui = await uiWith(id);
      fetcher = (p) async => throw const SocketException('offline');
      await ui.$2.sync(id, silent: true);
      expect(ui.$2.state.entryOf(id)!.failure, isA<SyncFailure>());

      fetcher = (p) async => _fetched(p, 'node-b', now);
      await newProcess();
      await updateDueInBackground(updater());
      backTo(ui);
      await catchUpWithBackground();
      expect(ui.$2.state.entryOf(id)!.failure, isNull);
      expect(ui.$2.state.entryOf(id)!.syncStatus, SyncStatus.success);
    });

    test('离开前更新时跳过了节点、后台更新成功：「跳过 N 个配置有错或不支持的节点」那一行去掉', () async {
      final id = await add();
      final ui = await uiWith(id);
      const skipped = [SkippedOutbound(tag: 'node-x', type: 'vless', reason: 'invalid uuid')];
      fetcher = (p) async => _fetched(p, 'node-a', now.subtract(const Duration(hours: 2)), skipped: skipped);
      await ui.$2.sync(id, silent: true);
      await catchUpWithBackground();
      expect(ui.$2.state.entryOf(id)!.skipped, skipped, reason: '后台没有更新过：留着');

      fetcher = (p) async => _fetched(p, 'node-b', now);
      await newProcess();
      await updateDueInBackground(updater());
      backTo(ui);
      await catchUpWithBackground();
      expect(ui.$2.state.entryOf(id)!.profile!.lastUpdated, now);
      expect(ui.$2.state.entryOf(id)!.skipped, isEmpty, reason: '上一次跳过的不再显示');
    });

    test('补做时写不了配置：照样显示新的更新时间和节点，异常照旧抛出；下次回来再补做', () async {
      final id = await add();
      final ui = await uiWith(id);
      expect(jsonEncode(ui.$2.state.entryOf(id)!.singBox!.toJson()), contains('node-a'), reason: '前提：条目是旧的');
      await killedAfterSave(id);
      backTo(ui);
      // 生效配置的位置上是一个目录：写不进去
      final config = await CoreStorage().getUsingConfig();
      await config.delete();
      final blocker = await Directory(config.path).create();

      await expectLater(catchUpWithBackground(), throwsA(isA<FileSystemException>()));
      final item = ui.$2.state.entryOf(id)!;
      expect(item.profile!.lastUpdated, now, reason: '补做失败时也要重读条目');
      expect(jsonEncode(item.singBox!.toJson()), contains('node-b'));
      expect(kernel.configAtReload, isEmpty);
      expect(SettingsStorage().backgroundUpdateUnapplied, isTrue, reason: '还没有补做完');

      await blocker.delete();
      await catchUpWithBackground();
      expect(kernel.configAtReload, [contains('node-b')]);
    });

    test('有一个订阅的文件读不了：别的订阅照样显示新的更新时间', () async {
      final broken = await add(url: 'https://example.com/other', node: 'node-c', lastUpdated: now);
      final id = await add();
      await File(await testProfilePathOf(tmpDir.path)(broken)).writeAsString('{');
      final ui = await uiWith(broken);
      await ui.$2.ensureLoaded(id);
      expect(ui.$2.state.items.keys, [broken, id], reason: '前提：读不了的排在前面');
      await newProcess();
      await updateDueInBackground(updater());

      backTo(ui);
      await catchUpWithBackground();
      expect(ui.$2.state.entryOf(id)!.profile!.lastUpdated, now);
      expect(ui.$2.state.entryOf(broken)!.syncStatus, SyncStatus.error);
    });

    test('后台没有更新过：条目不变，「更新失败」留着', () async {
      final id = await add();
      final ui = await uiWith(id);
      fetcher = (p) async => throw const SocketException('offline');
      await ui.$2.sync(id, silent: true);
      final before = ui.$2.state;
      await catchUpWithBackground();
      expect(ui.$2.state, same(before));
    });
  });

  group('两个订阅（第一个是选中的）', () {
    const otherUrl = 'https://example.com/other';

    test('只有没选中的到期：更新它，不重载', () async {
      await add(lastUpdated: now.subtract(const Duration(minutes: 10)));
      final other = await add(url: otherUrl, node: 'node-c');
      await updateDueInBackground(updater());

      await catchUpWithBackground();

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

    test('界面先等更新进程退出，再读数据库', () async {
      final id = await add();
      final ui = await newProcess();
      final exited = Completer<void>();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (c) {
        calls.add(c);
        return exited.future;
      });
      final caughtUp = catchUpWithBackground();
      await pumpEventQueue();
      expect(calls.single.method, 'waitForUpdateToStop');

      // 更新进程退出前写进去的，界面也要读到
      final other = ProfileRepository(db: db, pathOf: testProfilePathOf(tmpDir.path));
      await other.ready;
      await other.updateProfile(other.getProfile(id)!.copyWith(lastUpdated: Value(now)));
      expect(ui.getProfile(id)!.lastUpdated, isNot(now));
      exited.complete();
      await caughtUp;
      expect(ui.getProfile(id)!.lastUpdated, now);
    });

    test('没有要更新的：取消', () async {
      await scheduleBackgroundUpdate(null, now: now);
      expect(calls.single.arguments, isNull);
    });
  });
}

SubscriptionFetchResult _fetched(
  ProfileEntry p,
  String node,
  DateTime at, {
  List<SkippedOutbound> skipped = const [],
}) =>
    SubscriptionFetchResult(
      singBox: SingBox.fromJson(_config(node)),
      outboundsCount: 1,
      lastUpdated: at.millisecondsSinceEpoch,
      webPageUrl: '',
      subscribeUrl: p.url,
      name: p.name,
      isLocalFile: false,
      userInfo: null,
      skippedOutbounds: skipped,
    );
