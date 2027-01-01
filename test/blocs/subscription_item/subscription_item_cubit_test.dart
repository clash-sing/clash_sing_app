import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 最小可直解的 sing-box JSON（与插件 fetchAndParse 测试同款）。
/// direct 与带成员的 selector 不计入节点数，block 计入 → outboundsCount 为 1。
const kMinimalConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],"route":{}}';

void main() {
  late AppDatabase db;
  late Directory tmpDir;
  late ProfileRepository repo;

  setUp(() async {
    // sync→select→merge 全链路依赖：MMKV 系存储换 Memory、path_provider 指临时目录
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    tmpDir = await Directory.systemTemp.createTemp('subscription_item_test');
    mockPathProviderChannel(tmpDir.path);

    db = AppDatabase(NativeDatabase.memory());
    repo = ProfileRepository(
      db: db,
      pathOf: testProfilePathOf(tmpDir.path),
    );
    await repo.ready;
    sl.registerSingleton<ProfileRepository>(repo);
    // sync 尾部对当前选中订阅触发 select→merge，merge 消费 AppendRuleRepository
    //（首个 addProfile 自动置选中，该链路必达）——缺注册即抛 GetIt 未注册。
    // 沿用 Task 12 在 profile_cubit / add_subscription 两套件的同款 setup 补注册。
    final appendRuleRepo = AppendRuleRepository(db: db);
    await appendRuleRepo.ready;
    sl.registerSingleton<AppendRuleRepository>(appendRuleRepo);
    // sync 末尾经 sl 取 ProfileCubit（其构造再取 VpnBloc）
    sl.registerLazySingleton<VpnBloc>(() => VpnBloc(singBox: NoopFlutterSingBox()));
  });

  tearDown(() async {
    // DioClient 是跨测试存活的单例,复位其证书开关,避免用例间互相污染
    DioClient().allowBadCertificates = false;
    sl.reset();
    await db.close();
    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {}
  });

  test('加载不存在的 profile 进入错误态', () async {
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);

    await cubit.ensureLoaded(1);

    expect(cubit.state.entryOf(1)?.syncStatus, SyncStatus.error);
    expect(cubit.state.entryOf(1)?.error, contains('不存在'));
  });

  test('加载存在的 profile：读行并解析配置文件', () async {
    final aId = await repo.addProfile(
      entry: _entryOf('A'),
      configJson: kMinimalConfigJson,
    );
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);

    await cubit.ensureLoaded(aId);

    final entry = cubit.state.entryOf(aId);
    expect(entry?.syncStatus, SyncStatus.success);
    expect(entry?.profile?.name, 'A');
    expect(entry?.singBox?.outbounds, hasLength(3));
  });

  test('同步在途时编辑保存、随后同步失败：缓存里是编辑后的行，不回到旧行', () async {
    final aId = await repo.addProfile(
      entry: _entryOf('旧名', url: 'https://example.com/sub'),
      configJson: kMinimalConfigJson,
    );
    final fetchEntered = Completer<void>();
    final releaseFetch = Completer<void>();
    final cubit = SubscriptionItemCubit(
      fetcher: (profile) async {
        fetchEntered.complete();
        await releaseFetch.future;
        throw Exception('network down');
      },
    );
    addTearDown(cubit.close);

    final syncing = cubit.sync(aId, silent: true);
    await fetchEntered.future;
    // 抓取在途时用户改名并保存（URL 不变）
    await repo.updateProfile(repo.getProfile(aId)!.copyWith(name: '新名'));
    releaseFetch.complete();

    expect(await syncing, isFalse);
    final entry = cubit.state.entryOf(aId);
    expect(entry?.syncStatus, SyncStatus.error);
    expect(entry?.profile?.name, '新名');
  });

  test('已加载的条目不会重复加载', () async {
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);
    final emitted = <SubscriptionItemsState>[];
    final sub = cubit.stream.listen(emitted.add);
    addTearDown(sub.cancel);

    await cubit.ensureLoaded(1);
    await pumpEventQueue(); // stream 事件异步投递，等两次 emit 落定
    final countAfterFirst = emitted.length;
    await cubit.ensureLoaded(1);
    await pumpEventQueue();

    expect(countAfterFirst, greaterThan(0));
    expect(emitted.length, countAfterFirst);
  });

  test('正在读时再调 ensureLoaded：等这一次读完再返回，不读第二遍', () async {
    final aId = await repo.addProfile(
      entry: _entryOf('A'),
      configJson: kMinimalConfigJson,
    );
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);
    final emitted = <SubscriptionItemsState>[];
    final sub = cubit.stream.listen(emitted.add);
    addTearDown(sub.cancel);

    final first = cubit.ensureLoaded(aId);
    await cubit.ensureLoaded(aId);

    final entry = cubit.state.entryOf(aId);
    expect(entry?.isLoading, isFalse, reason: '返回时条目已经读好');
    expect(entry?.singBox?.outbounds, hasLength(3));
    await first;
    await pumpEventQueue();
    expect(emitted, hasLength(2), reason: '加载中、读好各一次');
  });

  test('库里没有这个订阅：读取结束后不卡住，之后有了这个订阅照常读', () async {
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);
    const limit = Duration(seconds: 5);

    await Future.wait([cubit.ensureLoaded(1), cubit.ensureLoaded(1)]).timeout(limit);
    await cubit.ensureLoaded(1).timeout(limit);
    expect(await cubit.sync(1, silent: true).timeout(limit), isFalse);
    expect(cubit.state.entryOf(1)?.syncStatus, SyncStatus.error);

    final id = await repo.addProfile(entry: _entryOf('A'), configJson: kMinimalConfigJson);
    expect(id, 1);
    cubit.invalidate(id);
    await cubit.ensureLoaded(id).timeout(limit);
    expect(cubit.state.entryOf(id)?.syncStatus, SyncStatus.success);
  });

  test('订阅文件不在：同时等着的都结束，之后的更新照常能用', () async {
    final aId = await repo.addProfile(entry: _entryOf('A'), configJson: kMinimalConfigJson);
    await File(testProfilePath(tmpDir.path, aId)).delete();
    final profileCubit = _ThrowingSelectProfileCubit(aId);
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final cubit = SubscriptionItemCubit(
      fetcher: (profile) async => _fetchResultOf(subscribeUrl: profile.url),
    );
    addTearDown(cubit.close);
    const limit = Duration(seconds: 5);

    await Future.wait([cubit.ensureLoaded(aId), cubit.ensureLoaded(aId)]).timeout(limit);
    expect(cubit.state.entryOf(aId)?.syncStatus, SyncStatus.error);

    expect(await cubit.sync(aId, silent: true).timeout(limit), isTrue);
    expect(cubit.state.entryOf(aId)?.syncStatus, SyncStatus.success);
    expect(cubit.state.entryOf(aId)?.singBox, isNotNull);
  });

  test('invalidate 清理已删除订阅的缓存', () async {
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);
    await cubit.ensureLoaded(1);
    expect(cubit.state.entryOf(1), isNotNull);

    cubit.invalidate(1);

    expect(cubit.state.entryOf(1), isNull);
  });

  // 以下用例断言 DioClient().allowBadCertificates 字段赋值，
  // 而非真实拦截行为：插件侧 badCertificateCallback 含 `kDebugMode ||`
  // 恒放行（仅 debug），测试运行在 debug 下无法断言真实拦截。
  group('withDownloadPolicy 按订阅 resolve 且单请求收敛证书策略', () {
    test('定制 allowInsecure=true：请求期间生效，完成后恢复全局 false', () async {
      // mockInit 后全局默认：allowInsecureConnections=false
      var duringRequest = false;
      await withDownloadPolicy(
        profile: _entryOf('A', allowInsecure: true),
        download: () async {
          duringRequest = DioClient().allowBadCertificates;
          return null;
        },
      );
      expect(duringRequest, isTrue); // 请求期间被 profile 定制值覆盖
      expect(DioClient().allowBadCertificates, isFalse); // 结束后恢复全局
    });

    test('定制 allowInsecure=false 覆盖全局 true：期间 false，完成后恢复 true', () async {
      SettingsStorage().allowInsecureConnections = true;
      var duringRequest = true;
      await withDownloadPolicy(
        profile: _entryOf('B', allowInsecure: false),
        download: () async {
          duringRequest = DioClient().allowBadCertificates;
          return null;
        },
      );
      expect(duringRequest, isFalse);
      expect(DioClient().allowBadCertificates, isTrue);
    });

    test('allowInsecure=null（未定制）跟随全局：期间与完成后均为全局值', () async {
      SettingsStorage().allowInsecureConnections = true;
      var duringRequest = false;
      await withDownloadPolicy(
        profile: _entryOf('C'), // userAgent/allowInsecure 均未定制
        download: () async {
          duringRequest = DioClient().allowBadCertificates;
          return null;
        },
      );
      expect(duringRequest, isTrue);
      expect(DioClient().allowBadCertificates, isTrue);
    });

    test('无 profile（新订阅路径）：期间与完成后均为全局值', () async {
      SettingsStorage().allowInsecureConnections = true;
      var duringRequest = false;
      await withDownloadPolicy(
        download: () async {
          duringRequest = DioClient().allowBadCertificates;
          return null;
        },
      );
      expect(duringRequest, isTrue);
      expect(DioClient().allowBadCertificates, isTrue);
    });

    test('下载抛错也恢复全局（finally 路径）', () async {
      await expectLater(
        withDownloadPolicy(
          profile: _entryOf('E', allowInsecure: true),
          download: () async => throw Exception('下载失败'),
        ),
        throwsA(isA<Exception>()),
      );
      expect(DioClient().allowBadCertificates, isFalse);
    });

    test('UA 口径：双 null → null；设全局后未定制回退全局；定制优先', () {
      // 双 null（mock 初始未设全局 UA）→ null，由 HTTP 客户端用默认 UA
      expect(resolveUserAgent(_entryOf('F')), isNull);
      SettingsStorage().userAgent = 'global-ua';
      expect(resolveUserAgent(_entryOf('G')), 'global-ua');
      expect(resolveUserAgent(_entryOf('H', userAgent: 'sub-ua')), 'sub-ua');
    });

    test('并发窗口串行化：后发起的订阅不覆盖在途下载的宽松策略', () async {
      // 复现「全部更新」(syncAll 不 await 地并发发起 sync) 的覆盖问题：
      // A 定制 allowInsecure=true，B 定制 false；A 的下载挂起期间 B 发起。
      // 串行化前 B 会立即把共享开关改成 false，A 后续握手读到错误策略。
      final aEntered = Completer<void>();
      final releaseA = Completer<void>();
      final events = <String>[];

      final futureA = withDownloadPolicy(
        profile: _entryOf('A', allowInsecure: true),
        download: () async {
          events.add('A:in:${DioClient().allowBadCertificates}');
          aEntered.complete();
          await releaseA.future; // 模拟网络请求在途
        },
      );
      await aEntered.future;

      final futureB = withDownloadPolicy(
        profile: _entryOf('B', allowInsecure: false),
        download: () async {
          events.add('B:in:${DioClient().allowBadCertificates}');
        },
      );
      await pumpEventQueue();
      // B 必须等 A 的窗口结束才进入；期间共享开关保持 A 的策略
      expect(events, ['A:in:true']);
      expect(DioClient().allowBadCertificates, isTrue);

      releaseA.complete();
      await futureA;
      await futureB;
      expect(events, ['A:in:true', 'B:in:false']);
      expect(DioClient().allowBadCertificates, isFalse); // 恢复全局
    });

    test('并发窗口串行化：全局放宽时后发起的严格订阅不提前收紧在途开关', () async {
      // 反向覆盖：全局 allowInsecure=true，A 未定制(跟随全局放宽)下载在途，
      // B 定制 false 发起——B 不得在 A 握手前把开关改成 false。
      SettingsStorage().allowInsecureConnections = true;
      final aEntered = Completer<void>();
      final releaseA = Completer<void>();
      final events = <String>[];

      final futureA = withDownloadPolicy(
        profile: _entryOf('A'), // 未定制，跟随全局 true
        download: () async {
          events.add('A:in:${DioClient().allowBadCertificates}');
          aEntered.complete();
          await releaseA.future;
        },
      );
      await aEntered.future;

      final futureB = withDownloadPolicy(
        profile: _entryOf('B', allowInsecure: false),
        download: () async {
          events.add('B:in:${DioClient().allowBadCertificates}');
        },
      );
      await pumpEventQueue();
      expect(events, ['A:in:true']);
      expect(DioClient().allowBadCertificates, isTrue);

      releaseA.complete();
      await futureA;
      await futureB;
      expect(events, ['A:in:true', 'B:in:false']);
      expect(DioClient().allowBadCertificates, isTrue); // 恢复全局
    });
  });

  test('sync 本地文件订阅：重抓解析、行更新并重写配置文件', () async {
    // 订阅源：另一个本地 JSON 文件（fetchAndParse 支持 file URI，无网络依赖）
    final subFile = File('${tmpDir.path}${Platform.pathSeparator}source.json');
    await subFile.writeAsString(kMinimalConfigJson);
    // 初始落盘为 2 出站的旧配置（须为合法 sing-box 顶层结构，_load 才能解析）
    const staleConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
        '[{"type":"selector","tag":"old","outbounds":["direct"]},'
        '{"type":"direct","tag":"direct"}],"route":{}}';
    final aId = await repo.addProfile(
      entry: _entryOf(
        'A',
        url: subFile.uri.toString(),
        // 预置旧主页链接:本地文件订阅无 profile-web-page-url 响应头,
        // fetch 结果回退 link.host = 空串,sync 须归一为 null(清掉旧值)
        webPageUrl: 'https://old.example.com',
      ),
      configJson: staleConfigJson,
    );
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);

    await cubit.ensureLoaded(aId);
    expect(cubit.state.entryOf(aId)?.singBox?.outbounds, hasLength(2));

    await cubit.sync(aId);
    // sync 尾部对当前选中订阅的 select 为 fire-and-forget（未 await）：
    // 排空其 continuation（select→merge），使其落在 tearDown 的 sl.reset()
    // 之前——否则 merge 读已注销的 AppendRuleRepository 抛未处理异步错误，
    // 且归属到哪个用例取决于调度时序（隔离跑绿、全文件跑红的根因）。
    await pumpEventQueue();

    final entry = cubit.state.entryOf(aId);
    expect(entry?.syncStatus, SyncStatus.success);
    expect(entry?.singBox?.outbounds, hasLength(3));
    // 行更新：节点数 / lastUpdated / url（规范化订阅地址）
    final row = repo.getProfile(aId)!;
    expect(row.outboundsCount, 1);
    expect(row.lastUpdated, isNotNull);
    expect(row.url, subFile.uri.toString());
    // webPageUrl 承接 fetch 结果：本地文件订阅回退空串 → 归一 null
    expect(row.webPageUrl, isNull);
    // 配置文件被重写为重抓结果
    expect(
      await File(testProfilePath(tmpDir.path, aId)).readAsString(),
      contains('"tag":"proxy"'),
    );
  });

  test('sync 下载完成后恢复全局证书策略（per-profile 不残留）', () async {
    // 订阅源：本地 JSON 文件（无网络依赖）；profile 定制 allowInsecure=true
    // 而全局为 false（mock 默认）——下载期间用 true，结束后必须回全局 false
    final subFile = File('${tmpDir.path}${Platform.pathSeparator}policy_ok.json');
    await subFile.writeAsString(kMinimalConfigJson);
    const staleConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
        '[{"type":"selector","tag":"old","outbounds":["direct"]},'
        '{"type":"direct","tag":"direct"}],"route":{}}';
    final aId = await repo.addProfile(
      entry: _entryOf('P', url: subFile.uri.toString(), allowInsecure: true),
      configJson: staleConfigJson,
    );
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);
    DioClient().allowBadCertificates = false; // 起始为全局值

    await cubit.ensureLoaded(aId);
    await cubit.sync(aId);
    await pumpEventQueue(); // 排空 sync 尾部未 await 的 select→merge

    expect(cubit.state.entryOf(aId)?.syncStatus, SyncStatus.success);
    expect(DioClient().allowBadCertificates, isFalse); // 恢复全局
  });

  test('sync 下载失败（订阅文件缺失）也恢复全局证书策略', () async {
    const staleConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
        '[{"type":"selector","tag":"old","outbounds":["direct"]},'
        '{"type":"direct","tag":"direct"}],"route":{}}';
    // file URI 指向不存在的文件：fetchAndParse 抛 File not exists
    final missingUrl =
        Uri.file('${tmpDir.path}${Platform.pathSeparator}no_such.json');
    final aId = await repo.addProfile(
      entry: _entryOf('Q', url: missingUrl.toString(), allowInsecure: true),
      configJson: staleConfigJson,
    );
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final cubit = SubscriptionItemCubit();
    addTearDown(cubit.close);
    DioClient().allowBadCertificates = false; // 起始为全局值

    await cubit.ensureLoaded(aId);
    await cubit.sync(aId);

    expect(cubit.state.entryOf(aId)?.syncStatus, SyncStatus.error);
    expect(DioClient().allowBadCertificates, isFalse); // 失败路径同样恢复
  });

  group('sync 返回值与去重', () {
    test('本地文件订阅更新成功返回 true', () async {
      final subFile = File('${tmpDir.path}${Platform.pathSeparator}ret_ok.json');
      await subFile.writeAsString(kMinimalConfigJson);
      final aId = await repo.addProfile(
        entry: _entryOf('R', url: subFile.uri.toString()),
        configJson: kMinimalConfigJson,
      );
      final profileCubit = ProfileCubit();
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);

      expect(await cubit.sync(aId), isTrue);
      await pumpEventQueue();
    });

    test('更新失败返回 false 且进入错误态（silent 不抛异常）', () async {
      const staleConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
          '[{"type":"selector","tag":"old","outbounds":["direct"]},'
          '{"type":"direct","tag":"direct"}],"route":{}}';
      final missingUrl =
          Uri.file('${tmpDir.path}${Platform.pathSeparator}no_such_ret.json');
      final aId = await repo.addProfile(
        entry: _entryOf('S', url: missingUrl.toString()),
        configJson: staleConfigJson,
      );
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);

      expect(await cubit.sync(aId, silent: true), isFalse);
      expect(cubit.state.entryOf(aId)?.syncStatus, SyncStatus.error);
    });

    test('在途时重复调用返回同一 future', () async {
      final subFile = File('${tmpDir.path}${Platform.pathSeparator}dedup.json');
      await subFile.writeAsString(kMinimalConfigJson);
      final aId = await repo.addProfile(
        entry: _entryOf('T', url: subFile.uri.toString()),
        configJson: kMinimalConfigJson,
      );
      final profileCubit = ProfileCubit();
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);

      final first = cubit.sync(aId);
      final second = cubit.sync(aId);
      expect(identical(first, second), isTrue);
      expect(await first, isTrue);
      await pumpEventQueue();
    });

    test('claimResult 只登记现在加入会拿到的那一次：拿着已经不是它的 future 登记，返回假', () async {
      final aId = await repo.addProfile(
        entry: _entryOf('T', url: 'https://example.com/sub'),
        configJson: kMinimalConfigJson,
      );
      final profileCubit = ProfileCubit();
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final entered = Completer<void>();
      final release = Completer<void>();
      final cubit = SubscriptionItemCubit(
        fetcher: (profile) async {
          if (!entered.isCompleted) entered.complete();
          await release.future;
          return _fetchResultOf(subscribeUrl: profile.url);
        },
      );
      addTearDown(cubit.close);

      final first = cubit.sync(aId);
      await entered.future;
      // 编辑保存排上重抓：这时加入拿到的是重抓，不再是 first
      final rerun = cubit.sync(aId, rerunIfInFlight: true);
      expect(cubit.claimResult(aId, first), isFalse, reason: 'first 的结果会被重抓取代，登记它没有意义');
      expect(cubit.claimResult(aId, rerun), isTrue);
      expect(cubit.claimResult(aId, rerun), isFalse, reason: '同一次只登记一次');

      release.complete();
      await first;
      await rerun;
      await pumpEventQueue();
    });

    test('profile 不存在返回 false', () async {
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);

      expect(await cubit.sync(999), isFalse);
    });
  });

  // 抓取是网络等待窗口：用户可能在此期间编辑/删除订阅行。sync 必须以
  // 抓取结束时的最新行为基底（而非抓取前的快照整行回写），否则会静默
  // 回滚用户刚保存的编辑。
  group('抓取期间行变更竞态（整行回写防护）', () {
    test('URL 被编辑：丢弃过期抓取结果，编辑保留、lastUpdated 不写', () async {
      final aId = await repo.addProfile(
        entry: _entryOf('旧名', url: 'https://old.example.com/sub'),
        configJson: kMinimalConfigJson,
      );
      final configPath = testProfilePath(tmpDir.path, aId);
      final configBefore =
          await File(configPath).readAsString(); // 抓取前配置文件内容
      final fetchEntered = Completer<void>();
      final releaseFetch = Completer<void>();
      var calls = 0;
      final cubit = SubscriptionItemCubit(
        fetcher: (profile) async {
          calls++;
          fetchEntered.complete();
          await releaseFetch.future;
          return _fetchResultOf(subscribeUrl: profile.url);
        },
      );
      addTearDown(cubit.close);

      final syncing = cubit.sync(aId);
      await fetchEntered.future;

      // 抓取在途时用户编辑保存（URL/名称/周期均变更）
      await repo.updateProfile(
        repo.getProfile(aId)!.copyWith(
          name: '新名',
          url: 'https://new.example.com/sub',
          autoUpdateInterval: const Value(30),
        ),
      );

      releaseFetch.complete();
      expect(await syncing, isTrue); // 被新编辑取代，不算失败
      await pumpEventQueue();

      final row = repo.getProfile(aId)!;
      expect(row.name, '新名');
      expect(row.url, 'https://new.example.com/sub');
      expect(row.autoUpdateInterval, 30);
      // 抓取结果整体丢弃：行字段与配置文件均未写
      expect(row.lastUpdated, isNull);
      expect(row.outboundsCount, isNull);
      expect(await File(configPath).readAsString(), configBefore);
      expect(calls, 1);
      // 缓存条目刷新为最新行（保留原 singBox）
      expect(
        cubit.state.entryOf(aId)?.profile?.url,
        'https://new.example.com/sub',
      );
    });

    test('非 URL 字段被编辑：编辑保留且抓取结果照常落库', () async {
      final aId = await repo.addProfile(
        entry: _entryOf('旧名', url: 'https://old.example.com/sub'),
        configJson: kMinimalConfigJson,
      );
      final profileCubit = ProfileCubit();
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final fetchEntered = Completer<void>();
      final releaseFetch = Completer<void>();
      final cubit = SubscriptionItemCubit(
        fetcher: (profile) async {
          fetchEntered.complete();
          await releaseFetch.future;
          return _fetchResultOf(
            subscribeUrl: profile.url,
            outboundsCount: 5,
          );
        },
      );
      addTearDown(cubit.close);

      final syncing = cubit.sync(aId);
      await fetchEntered.future;

      // 抓取在途时用户编辑保存（URL 未变，仅名称/周期变更）
      await repo.updateProfile(
        repo.getProfile(aId)!.copyWith(
          name: '新名',
          autoUpdateInterval: const Value(60),
        ),
      );

      releaseFetch.complete();
      expect(await syncing, isTrue);
      await pumpEventQueue();

      final row = repo.getProfile(aId)!;
      // 编辑字段保留（以最新行为基底）
      expect(row.name, '新名');
      expect(row.autoUpdateInterval, 60);
      // 抓取派生字段照常落库
      expect(row.url, 'https://old.example.com/sub');
      expect(row.outboundsCount, 5);
      expect(row.lastUpdated, DateTime.fromMillisecondsSinceEpoch(kFetchedEpochMillis));
    });

    test('rerunIfInFlight：在途结束后以编辑后的 URL 重新抓取', () async {
      final aId = await repo.addProfile(
        entry: _entryOf('旧名', url: 'https://old.example.com/sub'),
        configJson: kMinimalConfigJson,
      );
      final profileCubit = ProfileCubit();
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final firstEntered = Completer<void>();
      final releaseFirst = Completer<void>();
      final fetchedUrls = <String>[];
      var calls = 0;
      final cubit = SubscriptionItemCubit(
        fetcher: (profile) async {
          calls++;
          fetchedUrls.add(profile.url);
          if (calls == 1) {
            firstEntered.complete();
            await releaseFirst.future;
            return _fetchResultOf(
              subscribeUrl: profile.url,
              outboundsCount: 9,
              lastUpdated: 111000,
            );
          }
          return _fetchResultOf(
            subscribeUrl: profile.url,
            outboundsCount: 1,
            lastUpdated: 222000,
          );
        },
      );
      addTearDown(cubit.close);

      final first = cubit.sync(aId);
      await firstEntered.future;

      // 编辑保存：先落库新 URL，再要求「在途结束后重跑」
      await repo.updateProfile(
        repo.getProfile(aId)!.copyWith(
          name: '新名',
          url: 'https://new.example.com/sub',
        ),
      );
      final rerun = cubit.sync(aId, rerunIfInFlight: true);
      expect(identical(first, rerun), isFalse);

      releaseFirst.complete();
      expect(await first, isTrue);
      expect(await rerun, isTrue);
      await pumpEventQueue();

      expect(calls, 2);
      expect(fetchedUrls.first, 'https://old.example.com/sub');
      expect(fetchedUrls.last, 'https://new.example.com/sub');
      final row = repo.getProfile(aId)!;
      expect(row.name, '新名');
      expect(row.url, 'https://new.example.com/sub');
      // 最终行携带第二次（新 URL）抓取的数据
      expect(row.outboundsCount, 1);
      expect(row.lastUpdated, DateTime.fromMillisecondsSinceEpoch(222000));
    });

    test('订阅在抓取期间被删除：返回 false 且不写库', () async {
      final aId = await repo.addProfile(
        entry: _entryOf('待删除', url: 'https://old.example.com/sub'),
        configJson: kMinimalConfigJson,
      );
      final fetchEntered = Completer<void>();
      final releaseFetch = Completer<void>();
      final cubit = SubscriptionItemCubit(
        fetcher: (profile) async {
          fetchEntered.complete();
          await releaseFetch.future;
          return _fetchResultOf(subscribeUrl: profile.url);
        },
      );
      addTearDown(cubit.close);

      final syncing = cubit.sync(aId);
      await fetchEntered.future;

      await repo.deleteProfile(aId);

      releaseFetch.complete();
      expect(await syncing, isFalse);
      expect(repo.getProfile(aId), isNull);
    });
  });

  group('跳过的节点', () {
    const skippedA = SkippedOutbound(tag: 'node-a', type: 'shadowsocks', reason: 'unknown method: x');

    Future<int> addRow() async {
      final id = await repo.addProfile(entry: _entryOf('K'), configJson: kMinimalConfigJson);
      // 尾部的 select 与这组断言无关：用会失败的那个，只记日志
      final profileCubit = _ThrowingSelectProfileCubit(id);
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      return id;
    }

    test('更新成功时记下这次跳过的节点；下一次没跳过就清掉', () async {
      final id = await addRow();
      var skipped = [skippedA];
      final cubit = SubscriptionItemCubit(
        fetcher: (profile) async => _fetchResultOf(subscribeUrl: profile.url, skipped: skipped),
      );
      addTearDown(cubit.close);

      expect(await cubit.sync(id, silent: true), isTrue);
      expect(cubit.state.entryOf(id)?.skipped.map((s) => s.tag), ['node-a']);

      skipped = const [];
      expect(await cubit.sync(id, silent: true), isTrue);
      expect(cubit.state.entryOf(id)?.skipped, isEmpty);
    });

    test('更新失败时留着上一次跳过的节点（配置还是上一次的）', () async {
      final id = await addRow();
      var fail = false;
      final cubit = SubscriptionItemCubit(
        fetcher: (profile) async {
          if (fail) throw Exception('network down');
          return _fetchResultOf(subscribeUrl: profile.url, skipped: [skippedA]);
        },
      );
      addTearDown(cubit.close);

      await cubit.sync(id, silent: true);
      fail = true;
      expect(await cubit.sync(id, silent: true), isFalse);
      final entry = cubit.state.entryOf(id);
      expect(entry?.syncStatus, SyncStatus.error);
      expect(entry?.skipped.map((s) => s.tag), ['node-a']);
    });

    test('更新失败、节点不能跳过：条目上记下节点名；下一次成功就清掉', () async {
      final id = await addRow();
      var fail = true;
      final cubit = SubscriptionItemCubit(
        fetcher: (profile) async {
          if (fail) {
            throw Exception(
              'Invalid nodes cannot be skipped: route.final references node-b: unknown method: x '
              '(skipped: node-b (shadowsocks): unknown method: x)',
            );
          }
          return _fetchResultOf(subscribeUrl: profile.url);
        },
      );
      addTearDown(cubit.close);

      expect(await cubit.sync(id, silent: true), isFalse);
      expect(cubit.state.entryOf(id)?.failure, SyncFailure.nodesRejected);
      expect(cubit.state.entryOf(id)?.failureNodes, ['node-b']);

      fail = false;
      expect(await cubit.sync(id, silent: true), isTrue);
      expect(cubit.state.entryOf(id)?.failureNodes, isEmpty);
    });

    test('添加订阅时跳过的节点：条目还没加载也记得住，加载完就有', () async {
      final id = await repo.addProfile(entry: _entryOf('N'), configJson: kMinimalConfigJson);
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);

      cubit.noteSkipped(id, [skippedA]);
      await cubit.ensureLoaded(id);

      expect(cubit.state.entryOf(id)?.syncStatus, SyncStatus.success);
      expect(cubit.state.entryOf(id)?.skipped.map((s) => s.tag), ['node-a']);
    });

    test('添加订阅时跳过的节点：条目已经加载过，直接记上', () async {
      final id = await repo.addProfile(entry: _entryOf('M'), configJson: kMinimalConfigJson);
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);

      await cubit.ensureLoaded(id);
      cubit.noteSkipped(id, [skippedA]);

      expect(cubit.state.entryOf(id)?.skipped.map((s) => s.tag), ['node-a']);
    });

    test('添加订阅时跳过的节点：正在读时记下，读完就有；期间 reloadChanged 不动这个条目', () async {
      final id = await repo.addProfile(entry: _entryOf('L'), configJson: kMinimalConfigJson);
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);

      final loading = cubit.ensureLoaded(id);
      cubit.noteSkipped(id, [skippedA]);
      await cubit.reloadChanged();
      await loading;

      expect(cubit.state.entryOf(id)?.syncStatus, SyncStatus.success);
      expect(cubit.state.entryOf(id)?.skipped.map((s) => s.tag), ['node-a']);
    });

    test('添加订阅时没跳过节点：不建条目，也不影响之后的加载', () async {
      final id = await repo.addProfile(entry: _entryOf('E'), configJson: kMinimalConfigJson);
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);

      cubit.noteSkipped(id, const []);
      expect(cubit.state.entryOf(id), isNull);
      await cubit.ensureLoaded(id);
      expect(cubit.state.entryOf(id)?.skipped, isEmpty);
    });
  });

  test('sync 尾部 select 失败只记日志：不产生未处理异步错误，同步结果不变', () async {
    final aId = await repo.addProfile(
      entry: _entryOf('A', url: 'https://old.example.com/sub'),
      // 和抓取结果不同：内容变了才会走到尾部的 select
      configJson: kMinimalConfigJson.replaceAll('proxy', 'old'),
    );
    // 让 sync 尾部的 select 必失败（模拟 merge/落库异常）
    final throwingCubit = _ThrowingSelectProfileCubit(aId);
    addTearDown(throwingCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => throwingCubit);
    final cubit = SubscriptionItemCubit(
      fetcher: (profile) async => _fetchResultOf(subscribeUrl: profile.url),
    );
    addTearDown(cubit.close);

    // 在独立 zone 内捕获「未被 await/catch 的异步错误」：
    // 修复前 select 的失败会冒泡到全局 PlatformDispatcher.onError
    final unhandled = <Object>[];
    final results = <bool>[];
    await runZonedGuarded(() async {
      results.add(await cubit.sync(aId));
      await pumpEventQueue(); // 排空 select 失败后的 continuation
    }, (e, s) => unhandled.add(e));

    expect(results, [true]); // 同步结果不受 select 失败影响
    expect(unhandled, isEmpty); // 失败已被 catchError 吸收
  });
  group('更新成功后要不要重新合并配置、重载内核', () {
    // 写进配置文件的和更新时写的是同一种：抓取结果 jsonEncode(singBox.toJson())
    String fileJsonOf(SubscriptionFetchResult r) => jsonEncode(r.singBox.toJson());

    test('内容和配置文件里的一样：不调 select（连接中不重载内核），行照常更新', () async {
      final fetched = _fetchResultOf(subscribeUrl: 'https://example.com/sub');
      final aId = await repo.addProfile(entry: _entryOf('A'), configJson: fileJsonOf(fetched));
      final profileCubit = _CountingSelectProfileCubit(aId);
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final cubit = SubscriptionItemCubit(fetcher: (profile) async => fetched);
      addTearDown(cubit.close);

      expect(await cubit.sync(aId), isTrue);
      await pumpEventQueue();

      expect(profileCubit.selected, isEmpty);
      expect(
        repo.getProfile(aId)!.lastUpdated,
        DateTime.fromMillisecondsSinceEpoch(kFetchedEpochMillis),
      );
    });

    test('内容变了：照旧调 select，合并新配置', () async {
      final fetched = _fetchResultOf(subscribeUrl: 'https://example.com/sub');
      final aId = await repo.addProfile(entry: _entryOf('A'), configJson: kMinimalConfigJson.replaceAll('proxy', 'old'));
      final profileCubit = _CountingSelectProfileCubit(aId);
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final cubit = SubscriptionItemCubit(fetcher: (profile) async => fetched);
      addTearDown(cubit.close);

      expect(await cubit.sync(aId), isTrue);
      await pumpEventQueue();

      expect(profileCubit.selected, [aId]);
    });

    test('配置文件不在了：当作变了，照旧调 select', () async {
      final fetched = _fetchResultOf(subscribeUrl: 'https://example.com/sub');
      final aId = await repo.addProfile(entry: _entryOf('A'), configJson: fileJsonOf(fetched));
      await File(await testProfilePathOf(tmpDir.path)(aId)).delete();
      final profileCubit = _CountingSelectProfileCubit(aId);
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final cubit = SubscriptionItemCubit(fetcher: (profile) async => fetched);
      addTearDown(cubit.close);

      expect(await cubit.sync(aId), isTrue);
      await pumpEventQueue();

      expect(profileCubit.selected, [aId]);
    });

    // 编辑保存可能只改了名称、测速地址：合并配置要读它们，内容没变也要重新合并
    test('编辑保存的重抓：内容不变也调 select', () async {
      final fetched = _fetchResultOf(subscribeUrl: 'https://example.com/sub');
      final aId = await repo.addProfile(entry: _entryOf('A'), configJson: fileJsonOf(fetched));
      final profileCubit = _CountingSelectProfileCubit(aId);
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final cubit = SubscriptionItemCubit(fetcher: (profile) async => fetched);
      addTearDown(cubit.close);

      expect(await cubit.sync(aId, rerunIfInFlight: true), isTrue);
      await pumpEventQueue();

      expect(profileCubit.selected, [aId]);
    });

    test('编辑保存的重抓排在在途更新后面：内容不变也调 select，只调一次', () async {
      final fetched = _fetchResultOf(subscribeUrl: 'https://example.com/sub');
      final aId = await repo.addProfile(entry: _entryOf('A'), configJson: fileJsonOf(fetched));
      final profileCubit = _CountingSelectProfileCubit(aId);
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final firstEntered = Completer<void>();
      final releaseFirst = Completer<void>();
      var calls = 0;
      final cubit = SubscriptionItemCubit(
        fetcher: (profile) async {
          calls++;
          if (calls == 1) {
            firstEntered.complete();
            await releaseFirst.future;
          }
          return fetched;
        },
      );
      addTearDown(cubit.close);

      final first = cubit.sync(aId);
      await firstEntered.future;
      final rerun = cubit.sync(aId, rerunIfInFlight: true);

      releaseFirst.complete();
      expect(await first, isTrue);
      expect(await rerun, isTrue);
      await pumpEventQueue();

      expect(calls, 2);
      expect(profileCubit.selected, [aId]);
    });

    test('写配置文件时用户正好选中了这个订阅：写完照旧调 select，用上新内容', () async {
      // 换一个能在写配置文件前停住的仓库（同一个库、同一个目录）
      Completer<void>? gate;
      // 停在写配置文件之前时完成：这时 configChanged 已经算完
      final reachedWrite = Completer<void>();
      final basePath = testProfilePathOf(tmpDir.path);
      final gated = ProfileRepository(
        db: db,
        pathOf: (id) async {
          final g = gate;
          if (g != null) {
            if (!reachedWrite.isCompleted) reachedWrite.complete();
            await g.future;
          }
          return basePath(id);
        },
      );
      await gated.ready;
      sl.unregister<ProfileRepository>();
      sl.registerSingleton<ProfileRepository>(gated);
      final fetched = _fetchResultOf(subscribeUrl: 'https://example.com/sub');
      final aId = await gated.addProfile(entry: _entryOf('A'), configJson: kMinimalConfigJson);
      final pId = await gated.addProfile(entry: _entryOf('P'), configJson: fileJsonOf(fetched));
      final profileCubit = _CountingSelectProfileCubit(aId);
      addTearDown(profileCubit.close);
      sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
      final cubit = SubscriptionItemCubit(fetcher: (profile) async => fetched);
      addTearDown(cubit.close);

      gate = Completer<void>();
      final done = cubit.sync(pId);
      await reachedWrite.future;
      // 停在写配置文件之前：这时用户选中了 P
      profileCubit.pick(pId);
      gate.complete();
      gate = null;
      expect(await done, isTrue);
      await pumpEventQueue();

      expect(profileCubit.selected, [pId]);
    });
  });
}

/// 记下 select 被调用了几次、选的是哪个订阅；不真的合并配置。
class _CountingSelectProfileCubit extends ProfileCubit {
  _CountingSelectProfileCubit(int profileId)
    : super(
        initialProfileId: profileId,
        vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
      );

  final selected = <int>[];

  @override
  Future<void> select(int profileId) async => selected.add(profileId);

  /// 只换选中的订阅，不记进 [selected]（模拟别处已经选中、合并过）。
  void pick(int profileId) => emit(state.copyWith(profileId: profileId));
}

/// select 必失败的 ProfileCubit 替身：验证 sync 尾部的 fire-and-forget
/// 调用不会把异常泄漏到全局未处理错误处理器。
class _ThrowingSelectProfileCubit extends ProfileCubit {
  _ThrowingSelectProfileCubit(int profileId)
    : super(
        initialProfileId: profileId,
        vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
      );

  @override
  Future<void> select(int profileId) async {
    throw StateError('select 失败');
  }
}

/// 抓取完成时间戳（epoch 毫秒）固定值，便于断言 lastUpdated。
const kFetchedEpochMillis = 1700000000000;

/// 构造注入用的抓取结果（不触网、不读文件）；默认用最小 sing-box 配置。
SubscriptionFetchResult _fetchResultOf({
  required String subscribeUrl,
  int outboundsCount = 1,
  int lastUpdated = kFetchedEpochMillis,
  UserInfo? userInfo,
  List<SkippedOutbound> skipped = const [],
}) => SubscriptionFetchResult(
  singBox: SingBox.fromJson(
    jsonDecode(kMinimalConfigJson) as Map<String, dynamic>,
  ),
  name: 'fetched',
  outboundsCount: outboundsCount,
  lastUpdated: lastUpdated,
  subscribeUrl: subscribeUrl,
  webPageUrl: '',
  isLocalFile: false,
  userInfo: userInfo,
  skippedOutbounds: skipped,
);

ProfileEntry _entryOf(
  String name, {
  String url = 'https://example.com/sub',
  String? userAgent,
  bool? allowInsecure,
  String? webPageUrl,
}) =>
    ProfileEntry(
      id: 0,
      userOrder: 0,
      name: name,
      url: url,
      userAgent: userAgent,
      allowInsecure: allowInsecure,
      webPageUrl: webPageUrl,
    );
