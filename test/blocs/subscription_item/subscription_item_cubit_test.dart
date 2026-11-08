import 'dart:io';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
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
    AppendRuleStorage.mockInit();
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

  // 以下用例断言 DioClient().allowBadCertificates 字段被正确赋值，
  // 而非真实拦截行为：插件侧 badCertificateCallback 含 `kDebugMode ||`
  // 恒放行（仅 debug），测试运行在 debug 下无法断言真实拦截。
  group('prepareDownload 按订阅 resolve 下载策略', () {
    test('profile 定制 allowInsecure=true 覆盖全局 false，UA 用定制值', () {
      // mockInit 后全局默认：allowInsecureConnections=false、userAgent=null
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);
      final entry = _entryOf('A', userAgent: 'sub-ua', allowInsecure: true);

      final ua = cubit.prepareDownload(entry);

      expect(DioClient().allowBadCertificates, isTrue);
      expect(ua, 'sub-ua');
    });

    test('profile 定制 allowInsecure=false 覆盖全局 true，UA 回退全局', () {
      SettingsStorage().allowInsecureConnections = true;
      SettingsStorage().userAgent = 'global-ua';
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);
      final entry = _entryOf('B', allowInsecure: false);

      final ua = cubit.prepareDownload(entry);

      expect(DioClient().allowBadCertificates, isFalse);
      expect(ua, 'global-ua');
    });

    test('profile allowInsecure=null（未定制）跟随全局', () {
      SettingsStorage().allowInsecureConnections = true;
      SettingsStorage().userAgent = 'global-ua';
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);
      final entry = _entryOf('C'); // userAgent/allowInsecure 均未定制

      final ua = cubit.prepareDownload(entry);

      expect(DioClient().allowBadCertificates, isTrue);
      expect(ua, 'global-ua');
    });

    test('profile 与全局 UA 均未设置时返回 null（HTTP 客户端默认 UA）', () {
      final cubit = SubscriptionItemCubit();
      addTearDown(cubit.close);
      final entry = _entryOf('D');

      final ua = cubit.prepareDownload(entry);

      expect(ua, isNull);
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
      entry: _entryOf('A', url: subFile.uri.toString()),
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
    // 配置文件被重写为重抓结果
    expect(
      await File(testProfilePath(tmpDir.path, aId)).readAsString(),
      contains('"tag":"proxy"'),
    );
  });
}

ProfileEntry _entryOf(
  String name, {
  String url = 'https://example.com/sub',
  String? userAgent,
  bool? allowInsecure,
}) =>
    ProfileEntry(
      id: 0,
      userOrder: 0,
      name: name,
      url: url,
      userAgent: userAgent,
      allowInsecure: allowInsecure,
    );
