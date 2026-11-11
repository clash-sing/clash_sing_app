import 'dart:async';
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

    test('profile 不存在返回 false', () async {
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);

      expect(await cubit.sync(999), isFalse);
    });
  });
}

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
