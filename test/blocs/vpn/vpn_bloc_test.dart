import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_flutter_sing_box.dart';

void main() {
  late FakeFlutterSingBox fake;

  setUp(() {
    fake = FakeFlutterSingBox();
    addTearDown(fake.dispose);
  });

  Future<VpnBloc> createInitializedBloc() async {
    final bloc = VpnBloc(singBox: fake);
    addTearDown(bloc.close);
    bloc.add(const VpnInitRequested());
    await pumpEventQueue();
    return bloc;
  }

  test('订阅内核流并更新状态', () async {
    final bloc = await createInitializedBloc();

    fake.proxyStateController.add(const ProxyStarting());
    fake.clashModeController.add(_clashMode('rule'));
    fake.groupController.add([_group('proxy')]);
    fake.clientStatusController.add(_clientStatus(uplink: 100));
    await pumpEventQueue();

    expect(bloc.state.proxyState, isA<ProxyStarting>());
    expect(bloc.state.clashMode?.currentMode, 'rule');
    expect(bloc.state.groups, hasLength(1));
    expect(bloc.state.clientStatus?.uplink, 100);
  });

  test('异常停止把 errMessage 原样写入 error', () async {
    final bloc = await createInitializedBloc();

    fake.proxyStateController.add(const ProxyStopped(errMessage: '内核启动失败'));
    await pumpEventQueue();

    expect(bloc.state.error, '内核启动失败');
  });

  test('停止后清空 clashMode 与 groups', () async {
    final bloc = await createInitializedBloc();

    fake.proxyStateController.add(const ProxyStarted());
    fake.clashModeController.add(_clashMode('rule'));
    fake.groupController.add([_group('proxy')]);
    await pumpEventQueue();
    expect(bloc.state.clashMode, isNotNull);
    expect(bloc.state.groups, isNotEmpty);

    fake.proxyStateController.add(const ProxyStopped());
    await pumpEventQueue();

    expect(bloc.state.clashMode, isNull);
    expect(bloc.state.groups, isNull);
  });

  test('命令事件调用内核对应方法', () async {
    final bloc = await createInitializedBloc();

    bloc.add(const VpnStartRequested());
    bloc.add(const VpnStopRequested());
    bloc.add(const VpnClashModeChanged('global'));
    bloc.add(const VpnOutboundChanged(group: 'proxy', outbound: 'node'));
    bloc.add(const VpnUrlTest('proxy'));
    bloc.add(const VpnReloadRequested());
    bloc.add(const VpnGroupExpandChanged(group: 'proxy', isExpand: true));
    await pumpEventQueue();

    expect(fake.calls, [
      'startVpn',
      'stopVpn',
      'setClashMode:global',
      'selectOutbound:proxy:node',
      'urlTest:proxy',
      'serviceReload',
      'setGroupExpand:proxy:true',
    ]);
  });

  test('命令异常写入 error', () async {
    final bloc = await createInitializedBloc();
    fake.throwOnStart = true;

    bloc.add(const VpnStartRequested());
    await pumpEventQueue();

    expect(fake.calls, ['startVpn']);
    expect(bloc.state.error, isA<StateError>());
  });

  test('未初始化时命令不调用内核并写入错误', () async {
    final bloc = VpnBloc(singBox: fake);
    addTearDown(bloc.close);

    bloc.add(const VpnStartRequested());
    await pumpEventQueue();

    expect(fake.calls, isEmpty);
    expect(bloc.state.error, isA<StateError>());
  });

  test('connectedStatusStream 不可用时其余内核流仍工作', () async {
    fake.throwOnConnectedStatus = true;

    final bloc = await createInitializedBloc();
    expect(bloc.state.clientStatus, isNull);

    fake.proxyStateController.add(const ProxyStarted());
    await pumpEventQueue();

    expect(bloc.state.proxyState, isA<ProxyStarted>());
  });

  test('close 取消流订阅', () async {
    final bloc = await createInitializedBloc();
    await bloc.close();

    fake.proxyStateController.add(const ProxyStarted());
    await pumpEventQueue();

    expect(bloc.state.proxyState, isA<ProxyStopped>());
  });
}

ClientClashMode _clashMode(String currentMode) =>
    ClientClashMode(modes: const ['rule', 'global'], currentMode: currentMode);

ClientGroup _group(String tag) => ClientGroup(
  tag: tag,
  type: 'selector',
  selectable: true,
  selected: 'direct',
  isExpand: false,
);

ClientStatus _clientStatus({int uplink = 0, int downlink = 0}) => ClientStatus(
  memory: 0,
  goroutines: 0,
  connectionsIn: 0,
  connectionsOut: 0,
  trafficAvailable: true,
  uplink: uplink,
  downlink: downlink,
  uplinkTotal: 0,
  downlinkTotal: 0,
);
