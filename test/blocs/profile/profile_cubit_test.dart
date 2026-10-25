import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 只读状态、记录事件的 VpnBloc 替身：不初始化、不订阅任何内核流。
class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc(this._state) : super(singBox: _NoopSingBox());

  final VpnState _state;
  final List<VpnEvent> events = [];

  @override
  VpnState get state => _state;

  @override
  void add(VpnEvent event) => events.add(event);
}

/// 不触碰平台通道的插件替身。
class _NoopSingBox extends FlutterSingBox {
  @override
  Stream<ProxyState> get proxyStateStream => const Stream.empty();

  @override
  Stream<ClientClashMode> get clashModeStream => const Stream.empty();

  @override
  Stream<List<ClientGroup>> get groupStream => const Stream.empty();

  @override
  Stream<ClientStatus> get connectedStatusStream => const Stream.empty();
}

void main() {
  setUp(ProfileStorage.mockInit);

  test('运行中切换订阅：写入选中项并触发内核重载', () async {
    final vpn = _FakeVpnBloc(const VpnState(proxyState: ProxyStarted()));
    final cubit = ProfileCubit(vpnBloc: vpn);
    addTearDown(cubit.close);

    await cubit.select(3);

    expect(cubit.state.profileId, 3);
    expect(vpn.events, [isA<VpnReloadRequested>()]);
  });

  test('未运行时切换订阅：仅更新选中项，不下发内核事件', () async {
    final vpn = _FakeVpnBloc(const VpnState());
    final cubit = ProfileCubit(vpnBloc: vpn);
    addTearDown(cubit.close);

    await cubit.select(3);

    expect(cubit.state.profileId, 3);
    expect(vpn.events, isEmpty);
  });

  test('删除且无选中、运行中：停止内核并清零 profileId', () async {
    final vpn = _FakeVpnBloc(const VpnState(proxyState: ProxyStarted()));
    final cubit = ProfileCubit(vpnBloc: vpn);
    addTearDown(cubit.close);

    await cubit.deleteSelected();

    expect(cubit.state.profileId, 0);
    expect(vpn.events, [isA<VpnStopRequested>()]);
  });
}
