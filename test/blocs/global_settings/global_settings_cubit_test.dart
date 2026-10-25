import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 固定状态、记录事件的 VpnBloc 替身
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
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    ProfileStorage.mockInit(); // MergeSingboxConfig.merge() 读选中订阅
  });

  GlobalSettingsCubit create([VpnState vpnState = const VpnState()]) {
    final cubit = GlobalSettingsCubit(
      vpnBloc: _FakeVpnBloc(vpnState),
      defaultUserAgentLoader: () async => 'default-UA',
    );
    addTearDown(cubit.close);
    return cubit;
  }

  test('构造时同步读取持久化设置（无 loading 态）', () {
    SettingsStorage().userAgent = 'custom-UA';
    SettingsStorage().testUrl = 'https://test.example';

    final cubit = create();

    expect(cubit.state.userAgent, 'custom-UA');
    expect(cubit.state.testUrl, 'https://test.example');
    expect(cubit.state.defaultTestUrl, isNotEmpty);
  });

  test('异步加载默认 User-Agent 后更新状态', () async {
    final cubit = create();

    await pumpEventQueue();

    expect(cubit.state.defaultUserAgent, 'default-UA');
  });

  test('updateUserAgent 写入存储并更新状态', () {
    final cubit = create();

    cubit.updateUserAgent('new-UA');

    expect(cubit.state.userAgent, 'new-UA');
    expect(SettingsStorage().userAgent, 'new-UA');
  });

  test('运行中修改代理模式触发内核重载', () async {
    final vpn = _FakeVpnBloc(const VpnState(proxyState: ProxyStarted()));
    final cubit = GlobalSettingsCubit(
      vpnBloc: vpn,
      defaultUserAgentLoader: () async => '',
    );
    addTearDown(cubit.close);

    await cubit.updateProxyMode(ProxyMode.systemProxy);

    expect(CsSettingsStorage().proxyMode, ProxyMode.systemProxy);
    expect(cubit.state.proxyMode, ProxyMode.systemProxy);
    expect(vpn.events, [isA<VpnReloadRequested>()]);
  });

  test('未运行时修改端口不触发内核事件', () async {
    final vpn = _FakeVpnBloc(const VpnState());
    final cubit = GlobalSettingsCubit(
      vpnBloc: vpn,
      defaultUserAgentLoader: () async => '',
    );
    addTearDown(cubit.close);

    await cubit.updateMixedPort(7890);

    expect(CsSettingsStorage().mixedPort, 7890);
    expect(cubit.state.mixedPort, 7890);
    expect(vpn.events, isEmpty);
  });
}
