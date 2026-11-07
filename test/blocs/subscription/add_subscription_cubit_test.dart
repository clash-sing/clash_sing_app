import 'dart:io';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/subs/subs_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_path_provider.dart';
import '../../helpers/noop_flutter_sing_box.dart';

/// 最小可直解的 sing-box JSON（与插件 fetchAndParse 测试同款）。
const kMinimalConfigJson = '{"dns":{},"inbounds":[],"outbounds":'
    '[{"type":"selector","tag":"proxy","outbounds":["direct","reject"]},'
    '{"type":"direct","tag":"direct"},'
    '{"type":"block","tag":"reject"}],"route":{}}';

void main() {
  late AppDatabase db;
  late Directory tmpDir;
  late ProfileRepository repo;

  setUp(() async {
    // saveSubscription 首订阅自动选中会触发 select→merge，mock 全链路依赖
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    AppendRuleStorage.mockInit();
    tmpDir = await Directory.systemTemp.createTemp('add_subscription_test');
    mockPathProviderChannel(tmpDir.path);

    db = AppDatabase(NativeDatabase.memory());
    repo = ProfileRepository(
      db: db,
      pathOf: testProfilePathOf(tmpDir.path),
    );
    await repo.ready;
    sl.registerSingleton<ProfileRepository>(repo);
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

  test('validateLink 空值返回空提示', () {
    final cubit = AddSubscriptionCubit();
    addTearDown(cubit.close);

    expect(cubit.validateLink('', 'empty', 'invalid'), 'empty');
    expect(cubit.validateLink('https://example.com', 'empty', 'invalid'), isNull);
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
    // 配置文件已按仓库路径落盘
    expect(
      await File(testProfilePath(tmpDir.path, row.id)).readAsString(),
      contains('"tag":"proxy"'),
    );
    // 首个订阅保存后自动选中（经 select 落 app_state 并驱动 Cubit 状态）
    expect(repo.selectedProfileId, row.id);
    expect(profileCubit.state.profileId, row.id);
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
}

ProfileEntry _entryOf(String name, {required String url}) =>
    ProfileEntry(id: 0, userOrder: 0, name: name, url: url);
