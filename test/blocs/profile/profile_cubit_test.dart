import 'dart:io';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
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

/// 只读状态、记录事件的 VpnBloc 替身：不初始化、不订阅任何内核流。
class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc(this._state) : super(singBox: NoopFlutterSingBox());

  final VpnState _state;
  final List<VpnEvent> events = [];

  @override
  VpnState get state => _state;

  @override
  void add(VpnEvent event) => events.add(event);
}

void main() {
  late AppDatabase db;
  late Directory tmpDir;
  late ProfileRepository repo;

  setUp(() async {
    // merge() 全链路依赖：MMKV 系存储换 Memory、path_provider 通道指到临时目录
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    tmpDir = await Directory.systemTemp.createTemp('profile_cubit_test');
    mockPathProviderChannel(tmpDir.path);

    db = AppDatabase(NativeDatabase.memory());
    repo = ProfileRepository(
      db: db,
      pathOf: testProfilePathOf(tmpDir.path),
    );
    await repo.ready;
    sl.registerSingleton<ProfileRepository>(repo);
    // select/deleteSelected 会触发 merge,其读附加规则仓库——与生产装配保持一致
    final ruleRepo = AppendRuleRepository(db: db);
    await ruleRepo.ready;
    sl.registerSingleton<AppendRuleRepository>(ruleRepo);
  });

  tearDown(() async {
    sl.reset();
    await db.close();
    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {}
  });

  Future<int> addProfile(String name) =>
      repo.addProfile(entry: _entryOf(name), configJson: kMinimalConfigJson);

  test('运行中切换订阅：写入选中项并触发内核重载', () async {
    await addProfile('A');
    final bId = await addProfile('B');
    final vpn = _FakeVpnBloc(const VpnState(proxyState: ProxyStarted()));
    final cubit = ProfileCubit(vpnBloc: vpn);
    addTearDown(cubit.close);

    await cubit.select(bId);

    expect(cubit.state.profileId, bId);
    expect(repo.selectedProfileId, bId);
    expect(vpn.events, [isA<VpnReloadRequested>()]);
  });

  // Windows 上内核等着下载规则集时也是「连接中」：不重载的话，它会继续用上一个订阅
  test('连接中切换或删除订阅：同样触发内核重载', () async {
    await addProfile('A');
    final bId = await addProfile('B');
    final vpn = _FakeVpnBloc(const VpnState(proxyState: ProxyStarting()));
    final cubit = ProfileCubit(vpnBloc: vpn);
    addTearDown(cubit.close);

    await cubit.select(bId);
    expect(vpn.events, [isA<VpnReloadRequested>()]);

    await cubit.deleteSelected();
    expect(vpn.events, [isA<VpnReloadRequested>(), isA<VpnReloadRequested>()]);
  });

  test('未运行时切换订阅：仅更新选中项，不下发内核事件', () async {
    await addProfile('A');
    final bId = await addProfile('B');
    final vpn = _FakeVpnBloc(const VpnState());
    final cubit = ProfileCubit(vpnBloc: vpn);
    addTearDown(cubit.close);

    await cubit.select(bId);

    expect(cubit.state.profileId, bId);
    expect(vpn.events, isEmpty);
  });

  test('删除且有选中：合并配置、重载内核并保留原 profileId（原行为）', () async {
    final aId = await addProfile('A');
    final vpn = _FakeVpnBloc(const VpnState(proxyState: ProxyStarted()));
    final cubit = ProfileCubit(vpnBloc: vpn);
    addTearDown(cubit.close);

    await cubit.deleteSelected();

    expect(cubit.state.profileId, aId);
    expect(vpn.events, [isA<VpnReloadRequested>()]);
  });

  test('上一次连接失败的记录：对同一个订阅重新合并配置（改设置、改规则、更新成功都走 select）不清', () async {
    final id = await addProfile('A');
    final failed = _FakeVpnBloc(const VpnState(failure: VpnErrorKind.ruleSetDownload));
    final cubit = ProfileCubit(vpnBloc: failed, initialProfileId: id);
    addTearDown(cubit.close);
    await cubit.select(id);
    expect(failed.events.whereType<VpnFailureCleared>(), isEmpty);
  });

  test('上一次连接失败的记录：换订阅、删订阅时请 VpnBloc 清掉；没有失败记录时不发', () async {
    final failed = _FakeVpnBloc(const VpnState(failure: VpnErrorKind.ruleSetDownload));
    final cubit = ProfileCubit(vpnBloc: failed, initialProfileId: 0);
    addTearDown(cubit.close);
    final id = await addProfile('A');
    await cubit.select(id);
    expect(failed.events, [isA<VpnFailureCleared>()]);
    failed.events.clear();
    await cubit.deleteSelected();
    expect(failed.events, [isA<VpnFailureCleared>()]);

    final clean = _FakeVpnBloc(const VpnState());
    final cubit2 = ProfileCubit(vpnBloc: clean, initialProfileId: 0);
    addTearDown(cubit2.close);
    await cubit2.select(id);
    expect(clean.events, isEmpty);
  });

  test('删除且无选中、运行中或连接中：停止内核并清零 profileId', () async {
    for (final proxyState in const [ProxyStarted(), ProxyStarting()]) {
      final vpn = _FakeVpnBloc(VpnState(proxyState: proxyState));
      final cubit = ProfileCubit(vpnBloc: vpn);
      addTearDown(cubit.close);

      await cubit.deleteSelected();

      expect(cubit.state.profileId, 0);
      expect(vpn.events, [isA<VpnStopRequested>()]);
    }
  });
}

ProfileEntry _entryOf(String name) => ProfileEntry(
      id: 0,
      userOrder: 0,
      name: name,
      url: 'https://example.com/$name',
    );
