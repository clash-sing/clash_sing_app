import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:dio/dio.dart';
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

/// 2 出站旧配置（合法顶层结构，selector+direct 均不计节点 → outboundsCount 0）。
const kOldConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"old","outbounds":["direct"]},'
    '{"type":"direct","tag":"direct"}],"route":{}}';

void main() {
  late AppDatabase db;
  late Directory tmpDir;
  late ProfileRepository repo;

  setUp(() async {
    // saveSubscription 首订阅自动选中会触发 select→merge，mock 全链路依赖
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    tmpDir = await Directory.systemTemp.createTemp('add_subscription_test');
    mockPathProviderChannel(tmpDir.path);

    db = AppDatabase(NativeDatabase.memory());
    repo = ProfileRepository(
      db: db,
      pathOf: testProfilePathOf(tmpDir.path),
    );
    await repo.ready;
    sl.registerSingleton<ProfileRepository>(repo);
    // merge 全链路读附加规则仓库(select→merge),与生产装配保持一致
    final ruleRepo = AppendRuleRepository(db: db);
    await ruleRepo.ready;
    sl.registerSingleton<AppendRuleRepository>(ruleRepo);
    sl.registerLazySingleton<VpnBloc>(() => VpnBloc(singBox: NoopFlutterSingBox()));
    sl.registerLazySingleton<SubsCubit>(() => SubsCubit());
    sl.registerLazySingleton<SubscriptionItemCubit>(() => SubscriptionItemCubit());
    // ProfileCubit 由需要它的用例各自「先构造后注册」：
    // 保存/编辑用例须控制其构造时机（是否已读到选中行）
  });

  tearDown(() async {
    sl.reset();
    await db.close();
    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {}
  });

  test('更新表单字段', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    cubit.updateName('订阅A');
    cubit.updateLink('https://example.com/sub');
    cubit.updateInterval(1440);

    expect(cubit.state.name, '订阅A');
    expect(cubit.state.link, 'https://example.com/sub');
    expect(cubit.state.interval, 1440);
  });

  test('更新个性化字段：UA/测速URL 空白归一为 null，allowInsecure 可置三态', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    cubit
      ..updateUserAgent('  CustomUA/1.0  ')
      ..updateTestUrl('https://test.example/latency')
      ..updateAllowInsecure(true);

    expect(cubit.state.userAgent, 'CustomUA/1.0');
    expect(cubit.state.testUrl, 'https://test.example/latency');
    expect(cubit.state.allowInsecure, isTrue);

    // 空白输入归一为 null（= 回退全局）；三态开关可显式回到 null
    cubit
      ..updateUserAgent('   ')
      ..updateTestUrl('')
      ..updateAllowInsecure(null);
    expect(cubit.state.userAgent, isNull);
    expect(cubit.state.testUrl, isNull);
    expect(cubit.state.allowInsecure, isNull);
  });

  test('initPersonalization 以现有行初始化三字段（编辑模式回显）', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    cubit.initPersonalization(
      ProfileEntry(
        id: 1,
        userOrder: 0,
        name: 'A',
        url: 'https://example.com/sub',
        userAgent: 'ProfileUA',
        testUrl: 'https://p.example/latency',
        allowInsecure: false,
      ),
    );

    expect(cubit.state.userAgent, 'ProfileUA');
    expect(cubit.state.testUrl, 'https://p.example/latency');
    expect(cubit.state.allowInsecure, isFalse);
  });

  test('validateLink 空值返回空提示', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    expect(cubit.validateLink('', 'empty', 'invalid', 'scheme'), 'empty');
    expect(cubit.validateLink('https://example.com', 'empty', 'invalid', 'scheme'), isNull);
  });

  test('链接首尾的空白不影响校验结果', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    String? check(String? value) => cubit.validateLink(value, 'empty', 'invalid', 'scheme');

    expect(check(' https://example.com/sub'), isNull, reason: '前面带空格的正常链接应当通过校验');
    expect(check('   '), 'empty', reason: '只有空格的按没有填处理');
    expect(check(' http://['), 'invalid', reason: '去掉空格后仍解析不了的照样报错');
    expect(check(null), 'empty', reason: '没有值的按没有填处理');
  });

  test('开头不是 http://、https:// 的说清楚要怎么开头；本地文件和单个节点链接不在这里拦', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    String? check(String value) => cubit.validateLink(value, 'empty', 'invalid', 'scheme');

    for (final wrong in ['example.com/sub', 'https：//example.com/sub', '192.0.2.1:8080/sub', 'ftp://example.com/sub', 'htt', 'abc', 'https:/']) {
      expect(check(wrong), 'scheme', reason: wrong);
    }
    for (final right in [
      'http://example.com/sub',
      'HTTPS://example.com/sub',
      'file:///sdcard/sub.yaml',
      r'C:\sub.yaml',
      r'\\server\share\sub.yaml',
      // 保存时另有一句说明它是什么
      'ss://example-node',
    ]) {
      expect(check(right), isNull, reason: right);
    }
    // 存进去以后编辑页解析不了，会打不开
    expect(check('vless://id@2001:db8::1:443'), 'invalid', reason: '单个节点的链接也要解析得了');
  });

  test('validateInterval 小于 15 返回错误', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    expect(cubit.validateInterval('10', 'invalid'), 'invalid');
    expect(cubit.validateInterval('15', 'invalid'), isNull);
    expect(cubit.validateInterval('', 'invalid'), isNull);
  });

  test('saveSubscription 本地文件订阅：落行落盘并自动选中', () async {
    final subFile = File('${tmpDir.path}${Platform.pathSeparator}source.json');
    await subFile.writeAsString(kMinimalConfigJson);
    // 先构造 ProfileCubit（此刻无订阅 → profileId 0），
    // 保存后才能命中 saveSubscription 的 profileId<=0 → select 分支
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    cubit
      ..updateName('订阅A')
      ..updateLink(subFile.uri.toString())
      ..updateInterval(1440);
    final result = await cubit.saveSubscription();

    expect(result.isSuccess, isTrue);
    final profiles = repo.getProfiles();
    expect(profiles, hasLength(1));
    final row = profiles.single;
    expect(row.name, '订阅A');
    expect(row.url, subFile.uri.toString());
    expect(row.outboundsCount, 1);
    expect(row.lastUpdated, isNotNull);
    expect(row.autoUpdateInterval, 1440);
    // 本地文件订阅无 profile-web-page-url 响应头,fetch 回退 host 为空串
    // → 组装行时归一为 null(NULL = 无主页)
    expect(row.webPageUrl, isNull);
    // 配置文件已按仓库路径落盘
    expect(
      await File(testProfilePath(tmpDir.path, row.id)).readAsString(),
      contains('"tag":"proxy"'),
    );
    // 首个订阅保存后自动选中（经 select 落 app_state 并驱动 Cubit 状态）
    expect(repo.selectedProfileId, row.id);
    expect(profileCubit.state.profileId, row.id);
  });

  test('保存成功但跳过了节点：跳过的节点记到新订阅的条目上（添加页关了，只能在条目上说）', () async {
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    const skipped = SkippedOutbound(tag: 'node-a', type: 'shadowsocks', reason: 'unknown method: x');
    final cubit = AddSubscriptionCubit(
      fetch: ({required link, name, userAgent}) async => SubscriptionFetchResult(
        singBox: SingBox.fromJson(jsonDecode(kMinimalConfigJson) as Map<String, dynamic>),
        name: 'fetched',
        outboundsCount: 1,
        lastUpdated: 1700000000000,
        subscribeUrl: link.toString(),
        webPageUrl: '',
        isLocalFile: false,
        skippedOutbounds: const [skipped],
      ),
    );
    addTearDown(cubit.close);

    cubit
      ..updateName('订阅K')
      ..updateLink('https://example.com/sub');
    final result = await cubit.saveSubscription();

    expect(result.isSuccess, isTrue);
    final id = repo.getProfiles().single.id;
    final items = sl<SubscriptionItemCubit>();
    await items.ensureLoaded(id);
    expect(items.state.entryOf(id)?.skipped.map((s) => s.tag), ['node-a']);
  });

  test('保存失败、节点不能跳过：结果里带上节点名，添加页据此写出是哪个节点', () async {
    final cubit = AddSubscriptionCubit(
      fetch: ({required link, name, userAgent}) async => throw Exception(
        'Invalid nodes cannot be skipped: route.final references node-b: unknown method: x '
        '(skipped: node-b (shadowsocks): unknown method: x)',
      ),
    );
    addTearDown(cubit.close);

    cubit
      ..updateName('订阅R')
      ..updateLink('https://example.com/sub');
    final result = await cubit.saveSubscription();

    expect(result.isSuccess, isFalse);
    expect(result.failure, SyncFailure.nodesRejected);
    expect(result.nodes, ['node-b']);
  });

  test('保存期间表单又被改了（遮罩挡不住已经有焦点的键盘输入）：落库的是点保存那一刻的值，和下载用的一致', () async {
    final subFile = File('${tmpDir.path}${Platform.pathSeparator}source2.json');
    await subFile.writeAsString(kMinimalConfigJson);
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final gate = Completer<void>();
    final cubit = AddSubscriptionCubit(
      fetch: ({required link, name, userAgent}) async {
        await gate.future;
        return ProfileService().fetchAndParse(link: link, name: name, userAgent: userAgent);
      },
    );
    addTearDown(cubit.close);

    cubit
      ..updateName('订阅A')
      ..updateLink(subFile.uri.toString())
      ..updateInterval(1440)
      ..updateAllowInsecure(true);
    final saving = cubit.saveSubscription();
    // 下载还没回来，表单被改了：页面在链接变化时会把证书选择清回「跟随全局」
    cubit
      ..updateAllowInsecure(null)
      ..updateInterval(null);
    gate.complete();
    expect((await saving).isSuccess, isTrue);

    final row = repo.getProfiles().single;
    expect(row.allowInsecure, isTrue);
    expect(row.autoUpdateInterval, 1440);
  });

  test('保存期间取消：马上停止等待；下载迟到回来也不写库、不选中，结果标为已取消', () async {
    final subFile = File('${tmpDir.path}${Platform.pathSeparator}source-cancel.json');
    await subFile.writeAsString(kMinimalConfigJson);
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final gate = Completer<void>();
    final started = Completer<void>();
    final cubit = AddSubscriptionCubit(
      fetch: ({required link, name, userAgent}) async {
        started.complete();
        await gate.future;
        return ProfileService().fetchAndParse(link: link, name: name, userAgent: userAgent);
      },
    );
    addTearDown(cubit.close);

    cubit.updateLink(subFile.uri.toString());
    final saving = cubit.saveSubscription();
    expect(cubit.state.isLoading, isTrue);

    // 下载已经发出再取消
    await started.future;
    expect(cubit.cancelSave(), isTrue);
    // 不等下载：取消那一刻就不再转圈
    expect(cubit.state.isLoading, isFalse);

    gate.complete();
    final result = await saving;
    expect(result.isSuccess, isFalse);
    expect(result.cancelled, isTrue);
    expect(result.failure, isNull);
    expect(repo.getProfiles(), isEmpty);
    expect(profileCubit.state.profileId, lessThanOrEqualTo(0));
    expect(cubit.state.isLoading, isFalse);
  });

  test('取消以后再保存一次：前一次迟到的结果不影响这一次', () async {
    final subFile = File('${tmpDir.path}${Platform.pathSeparator}source-again.json');
    await subFile.writeAsString(kMinimalConfigJson);
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final gates = [Completer<void>(), Completer<void>()];
    final started = Completer<void>();
    var calls = 0;
    final cubit = AddSubscriptionCubit(
      fetch: ({required link, name, userAgent}) async {
        if (!started.isCompleted) started.complete();
        await gates[calls++].future;
        return ProfileService().fetchAndParse(link: link, name: name, userAgent: userAgent);
      },
    );
    addTearDown(cubit.close);

    cubit.updateLink(subFile.uri.toString());
    final first = cubit.saveSubscription();
    // 前一次的下载已经发出再取消
    await started.future;
    cubit.cancelSave();
    final second = cubit.saveSubscription();
    gates[0].complete();
    expect((await first).cancelled, isTrue);
    // 前一次回来了，这一次还在等：仍在转圈
    expect(cubit.state.isLoading, isTrue);
    expect(repo.getProfiles(), isEmpty);

    gates[1].complete();
    final result = await second;
    expect(result.isSuccess, isTrue);
    expect(result.cancelled, isFalse);
    expect(repo.getProfiles(), hasLength(1));
    expect(cubit.state.isLoading, isFalse);
  });

  test('排队等前一个下载时取消：轮到它时不再发出请求，结果标为已取消', () async {
    final subFile = File('${tmpDir.path}${Platform.pathSeparator}source-queued.json');
    await subFile.writeAsString(kMinimalConfigJson);
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final gate = Completer<void>();
    final started = Completer<void>();
    var calls = 0;
    final cubit = AddSubscriptionCubit(
      fetch: ({required link, name, userAgent}) async {
        calls++;
        if (!started.isCompleted) started.complete();
        await gate.future;
        return ProfileService().fetchAndParse(link: link, name: name, userAgent: userAgent);
      },
    );
    addTearDown(cubit.close);

    cubit.updateLink(subFile.uri.toString());
    final first = cubit.saveSubscription();
    await started.future;
    cubit.cancelSave();
    // 前一次的下载还没回来：这一次排在后面等
    final second = cubit.saveSubscription();
    cubit.cancelSave();
    gate.complete();
    expect((await first).cancelled, isTrue);

    final result = await second;
    expect(result.isSuccess, isFalse);
    expect(result.cancelled, isTrue);
    expect(result.failure, isNull);
    expect(calls, 1, reason: '已经取消、还没开始的保存不应再发出下载请求');
    expect(repo.getProfiles(), isEmpty);
    expect(cubit.state.isLoading, isFalse);
  });

  test('下载已经发出后取消、下载失败回来：结果标为已取消，不带失败原因', () async {
    final gate = Completer<void>();
    final started = Completer<void>();
    final cubit = AddSubscriptionCubit(
      fetch: ({required link, name, userAgent}) async {
        started.complete();
        await gate.future;
        throw Exception('connection refused');
      },
    );
    addTearDown(cubit.close);

    cubit.updateLink('https://example.com/sub');
    final saving = cubit.saveSubscription();
    await started.future;
    cubit.cancelSave();
    gate.complete();

    final result = await saving;
    expect(result.isSuccess, isFalse);
    expect(result.cancelled, isTrue);
    expect(result.failure, isNull);
    expect(result.errorMsg, isNull);
    expect(repo.getProfiles(), isEmpty);
    expect(cubit.state.isLoading, isFalse);
  });

  test('取消有没有起作用：没有在保存时返回 false；下载已经回来、正在写库时返回 false，仍在转圈，保存照常完成', () async {
    final subFile = File('${tmpDir.path}${Platform.pathSeparator}source-late-cancel.json');
    await subFile.writeAsString(kMinimalConfigJson);
    // 换一个在写配置文件时停住的仓库（同一个库）：第一次取配置文件路径时报「正在写」，
    // 等放行后才往下写。这时行已经进库，保存还没结束
    final writing = Completer<void>();
    final release = Completer<void>();
    final basePathOf = testProfilePathOf(tmpDir.path);
    final gatedRepo = ProfileRepository(
      db: db,
      pathOf: (id) async {
        if (!writing.isCompleted) {
          writing.complete();
          await release.future;
        }
        return basePathOf(id);
      },
    );
    await gatedRepo.ready;
    sl.unregister<ProfileRepository>();
    sl.registerSingleton<ProfileRepository>(gatedRepo);
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final cubit = AddSubscriptionCubit(
      fetch: ({required link, name, userAgent}) =>
          ProfileService().fetchAndParse(link: link, name: name, userAgent: userAgent),
    );
    addTearDown(cubit.close);
    // 没有在保存：没有可取消的
    expect(cubit.cancelSave(), isFalse);

    cubit.updateLink(subFile.uri.toString());
    final saving = cubit.saveSubscription();
    // 停在写库中途：下载已经回来，保存还没结束
    await writing.future;
    expect(cubit.cancelSave(), isFalse);
    expect(cubit.state.isLoading, isTrue);

    release.complete();
    final result = await saving;
    expect(result.isSuccess, isTrue);
    expect(result.cancelled, isFalse);
    expect(gatedRepo.getProfiles(), hasLength(1));
    expect(cubit.state.isLoading, isFalse);
  });

  test('保存单个节点链接（ss://、vmess:// 等）：不去下载，直接报「单个节点链接」', () async {
    var calls = 0;
    final cubit = AddSubscriptionCubit(
      fetch: ({required link, name, userAgent}) async {
        calls++;
        throw StateError('不该下载');
      },
    );
    addTearDown(cubit.close);
    for (final link in ['ss://YWVzLTEyOC1nY206dGVzdA@192.0.2.1:8388#node-a', 'VMESS://eyJhZGQiOiIxOTIuMC4yLjEifQ==', 'hy2://pw@192.0.2.1:443']) {
      cubit.updateLink(link);
      final result = await cubit.saveSubscription();
      expect(result.isSuccess, isFalse, reason: link);
      expect(result.failure, SyncFailure.nodeLink, reason: link);
      expect(cubit.state.isLoading, isFalse);
    }
    expect(calls, 0);
    expect(repo.getProfiles(), isEmpty);
  });

  test('服务器回了错误状态码：结果里带上状态码，添加页据此写出是哪一种', () async {
    final options = RequestOptions(path: 'https://example.com/sub');
    final cubit = AddSubscriptionCubit(
      fetch: ({required link, name, userAgent}) async => throw DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response<dynamic>(requestOptions: options, statusCode: 404),
      ),
    );
    addTearDown(cubit.close);
    cubit.updateLink('https://example.com/sub');
    final result = await cubit.saveSubscription();
    expect(result.failure, SyncFailure.linkInvalid);
    expect(result.statusCode, 404);
  });

  test('updateProfile 编辑保存：更新 name/url/interval，不改配置文件', () async {
    // 先构造 ProfileCubit（profileId 0 ≠ 待编辑行），避免编辑保存触发
    // 「选中订阅变更后 sync」分支去重抓旧 url
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final aId = await repo.addProfile(
      entry: _entryOf('旧名', url: 'https://old.example.com/sub'),
      configJson: kMinimalConfigJson,
    );
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    cubit
      ..updateName('新名')
      ..updateLink('https://new.example.com/sub')
      ..updateInterval(30);
    final result = await cubit.updateProfile(repo.getProfile(aId)!);

    expect(result.isSuccess, isTrue);
    final row = repo.getProfile(aId)!;
    expect(row.name, '新名');
    expect(row.url, 'https://new.example.com/sub');
    expect(row.autoUpdateInterval, 30);
    // 不传 configJson 的编辑保存不重写配置文件
    expect(
      await File(testProfilePath(tmpDir.path, aId)).readAsString(),
      kMinimalConfigJson,
    );
  });

  test('编辑非当前订阅后，订阅卡的缓存跟着更新（回归）', () async {
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final aId = await repo.addProfile(
      entry: _entryOf('旧名', url: 'https://old.example.com/sub'),
      configJson: kMinimalConfigJson,
    );
    // 订阅卡已经显示过：条目进了缓存
    final itemCubit = sl<SubscriptionItemCubit>();
    await itemCubit.ensureLoaded(aId);
    expect(itemCubit.state.entryOf(aId)?.profile?.name, '旧名');
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    cubit
      ..updateName('新名')
      ..updateLink('https://old.example.com/sub');
    await cubit.updateProfile(repo.getProfile(aId)!);
    // 订阅卡重建时会再调 ensureLoaded
    await itemCubit.ensureLoaded(aId);

    expect(itemCubit.state.entryOf(aId)?.profile?.name, '新名');
  });

  test('编辑非当前订阅只就地更新缓存行：同步状态与已解析配置都保留', () async {
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final aId = await repo.addProfile(
      entry: _entryOf('旧名', url: 'https://old.example.com/sub'),
      configJson: kMinimalConfigJson,
    );
    // 换成抓取必失败的 cubit，让缓存条目处于「同步失败」态（保留 profile / singBox）
    sl.unregister<SubscriptionItemCubit>();
    final itemCubit = SubscriptionItemCubit(
      fetcher: (_) async => throw Exception('network down'),
    );
    addTearDown(itemCubit.close);
    sl.registerSingleton<SubscriptionItemCubit>(itemCubit);
    await itemCubit.ensureLoaded(aId);
    await itemCubit.sync(aId, silent: true);
    expect(itemCubit.state.entryOf(aId)?.syncStatus, SyncStatus.error);
    expect(itemCubit.state.entryOf(aId)?.singBox, isNotNull);

    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);
    cubit
      ..updateName('新名')
      ..updateLink('https://old.example.com/sub');
    await cubit.updateProfile(repo.getProfile(aId)!);

    final entry = itemCubit.state.entryOf(aId);
    expect(entry?.profile?.name, '新名');
    // 不能整条清缓存再重载：失败标记与已解析配置都必须原地保留
    expect(entry?.syncStatus, SyncStatus.error);
    expect(entry?.singBox, isNotNull);
  });

  test('updateProfile 保存个性化三字段：UA/测速URL/证书校验随表单落行', () async {
    // 先构造 ProfileCubit（profileId 0 ≠ 待编辑行），避免编辑保存触发 sync 分支
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final aId = await repo.addProfile(
      entry: _entryOf('旧名', url: 'https://old.example.com/sub'),
      configJson: kMinimalConfigJson,
    );
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    cubit
      ..updateName('新名')
      ..updateLink('https://new.example.com/sub')
      ..updateInterval(30)
      ..updateUserAgent('MyUA/1.0')
      ..updateTestUrl('https://test.example/latency')
      ..updateAllowInsecure(true);
    final result = await cubit.updateProfile(repo.getProfile(aId)!);

    expect(result.isSuccess, isTrue);
    final row = repo.getProfile(aId)!;
    expect(row.userAgent, 'MyUA/1.0');
    expect(row.testUrl, 'https://test.example/latency');
    expect(row.allowInsecure, isTrue);
  });

  test('updateProfile 清空个性化三字段：空输入写 NULL 回退全局', () async {
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    // 预置三字段已有定制值，编辑清空后应写 NULL
    final aId = await repo.addProfile(
      entry: ProfileEntry(
        id: 0,
        userOrder: 0,
        name: '旧名',
        url: 'https://old.example.com/sub',
        userAgent: 'OldUA',
        testUrl: 'https://old.example/latency',
        allowInsecure: true,
      ),
      configJson: kMinimalConfigJson,
    );
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    cubit
      ..updateName('新名')
      ..updateLink('https://new.example.com/sub')
      ..updateInterval(30)
      ..updateUserAgent('   ')
      ..updateTestUrl('')
      ..updateAllowInsecure(null);
    final result = await cubit.updateProfile(repo.getProfile(aId)!);

    expect(result.isSuccess, isTrue);
    final row = repo.getProfile(aId)!;
    expect(row.userAgent, isNull);
    expect(row.testUrl, isNull);
    expect(row.allowInsecure, isNull);
  });

  test('编辑已选中订阅触发 sync：以新 url 重抓且不回滚新 name/url（回归）', () async {
    // 两个本地订阅源：旧 url → old.json（0 可计节点），编辑改为 new.json（1 可计节点）
    final oldFile = File('${tmpDir.path}${Platform.pathSeparator}old.json');
    await oldFile.writeAsString(kOldConfigJson);
    final newFile = File('${tmpDir.path}${Platform.pathSeparator}new.json');
    await newFile.writeAsString(kMinimalConfigJson);

    // 先建行再构造 ProfileCubit → state.profileId == aId（选中），
    // 编辑保存才会命中「选中订阅变更后 sync」分支
    final aId = await repo.addProfile(
      entry: _entryOf('旧名', url: oldFile.uri.toString()),
      configJson: kOldConfigJson,
    );
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    // 预热条目缓存：模拟「编辑前订阅已被列表页加载」（旧 name/url 进缓存），
    // 这是触发 sync 用缓存旧值回写的关键前置
    await sl<SubscriptionItemCubit>().ensureLoaded(aId);
    expect(sl<SubscriptionItemCubit>().state.entryOf(aId)?.profile?.name, '旧名');

    cubit
      ..updateName('新名')
      ..updateLink(newFile.uri.toString())
      ..updateInterval(30);
    await cubit.updateProfile(repo.getProfile(aId)!);
    // updateProfile 内 sync 为 fire-and-forget，轮询等待其落定：
    // 完成信号 = 条目缓存已被 sync 刷新为编辑后的行（name 变为编辑值）
    final itemCubit = sl<SubscriptionItemCubit>();
    for (var i = 0; i < 100; i++) {
      final e = itemCubit.state.entryOf(aId);
      if (e?.syncStatus == SyncStatus.success && e?.profile?.name == '新名') {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    final row = repo.getProfile(aId)!;
    // 新编辑值保留：随后的 sync 不得以缓存旧条目为基底整行回写回滚
    expect(row.name, '新名');
    expect(row.url, newFile.uri.toString());
    // 以新 url 抓取：可计节点数来自 new.json（1），old.json 为 0
    expect(row.outboundsCount, 1);
  });

  test('updateProfile 以仓库最新行为基底：页面旧快照不回滚后台更新的用量/时间戳', () async {
    // 先构造 ProfileCubit（profileId 0 ≠ 待编辑行），避免编辑保存触发 sync 分支
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final aId = await repo.addProfile(
      entry: _entryOf('旧名', url: 'https://old.example.com/sub'),
      configJson: kMinimalConfigJson,
    );
    // 页面 initState 读到的旧快照（此时 lastUpdated/用量均未写入）
    final staleRow = repo.getProfile(aId)!;
    // 编辑期间后台自动更新完成了落库
    final backgroundLastUpdated =
        DateTime.fromMillisecondsSinceEpoch(1700000000000);
    await repo.updateProfile(
      staleRow.copyWith(
        lastUpdated: Value(backgroundLastUpdated),
        uploadBytes: const Value(111),
        downloadBytes: const Value(222),
        totalBytes: const Value(333),
      ),
    );

    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);
    cubit
      ..updateName('新名')
      ..updateLink('https://new.example.com/sub')
      ..updateInterval(30);
    final result = await cubit.updateProfile(staleRow);

    expect(result.isSuccess, isTrue);
    final row = repo.getProfile(aId)!;
    // 表单编辑字段生效
    expect(row.name, '新名');
    expect(row.url, 'https://new.example.com/sub');
    expect(row.autoUpdateInterval, 30);
    // 后台更新的字段不被旧快照回滚
    expect(row.lastUpdated, backgroundLastUpdated);
    expect(row.uploadBytes, 111);
    expect(row.downloadBytes, 222);
    expect(row.totalBytes, 333);
  });

  /// 下载结果固定为 [kMinimalConfigJson] 的添加入口。
  AddSubscriptionCubit fixedFetchCubit() => AddSubscriptionCubit(
    fetch: ({required link, name, userAgent}) async => SubscriptionFetchResult(
      singBox: SingBox.fromJson(jsonDecode(kMinimalConfigJson) as Map<String, dynamic>),
      name: name ?? 'fetched',
      outboundsCount: 1,
      lastUpdated: 1700000000000,
      subscribeUrl: link.toString(),
      webPageUrl: '',
      isLocalFile: false,
    ),
  );

  test('当前订阅的配置文件已经不在（数据库还留着这一行）：新加的订阅成为当前，生效配置按它写', () async {
    // Windows 上数据库在 Roaming，配置文件在 Local；卸载程序以前只删 Local，数据库留下时
    // 重装后就是这个样子：行还在、仍是当前，配置文件没了。手机上这一行读不出配置、不显示，桌面的订阅表写「配置文件读不到」
    final oldId = await repo.addProfile(
      entry: _entryOf('旧订阅', url: 'https://example.com/old'),
      configJson: kMinimalConfigJson,
    );
    await File(testProfilePath(tmpDir.path, oldId)).delete();
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    expect(profileCubit.state.profileId, oldId);
    final cubit = fixedFetchCubit();
    addTearDown(cubit.close);

    cubit
      ..updateName('示例订阅')
      ..updateLink('https://example.com/sub');
    final result = await cubit.saveSubscription();

    expect(result.isSuccess, isTrue);
    final newId = repo.getProfiles().singleWhere((p) => p.name == '示例订阅').id;
    expect(profileCubit.state.profileId, newId);
    expect(repo.selectedProfileId, newId);
    // 连接时内核读的就是这份：没写出来，连接会报「找不到文件」
    final usingConfig = await CoreStorage().getUsingConfig();
    expect(await usingConfig.exists(), isTrue);
    expect(await usingConfig.readAsString(), contains('"tag":"proxy"'));
  });

  test('当前订阅能用：再加一个订阅，当前的不变', () async {
    final oldId = await repo.addProfile(
      entry: _entryOf('旧订阅', url: 'https://example.com/old'),
      configJson: kMinimalConfigJson,
    );
    final profileCubit = ProfileCubit();
    addTearDown(profileCubit.close);
    sl.registerLazySingleton<ProfileCubit>(() => profileCubit);
    final cubit = fixedFetchCubit();
    addTearDown(cubit.close);

    cubit
      ..updateName('示例订阅')
      ..updateLink('https://example.com/sub');
    expect((await cubit.saveSubscription()).isSuccess, isTrue);

    expect(profileCubit.state.profileId, oldId);
    expect(repo.selectedProfileId, oldId);
  });
}

ProfileEntry _entryOf(String name, {required String url}) =>
    ProfileEntry(id: 0, userOrder: 0, name: name, url: url);
