import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';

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

  test('重载配置后内核报来负的网速：按 0 处理，累计流量照原样', () async {
    final bloc = await createInitializedBloc();
    fake.proxyStateController.add(const ProxyStarted());

    fake.clientStatusController.add(_clientStatus(uplink: -2048, downlink: -5242880, downlinkTotal: 300));
    await pumpEventQueue();

    expect(bloc.state.clientStatus?.uplink, 0);
    expect(bloc.state.clientStatus?.downlink, 0);
    expect(bloc.state.clientStatus?.downlinkTotal, 300);

    fake.clientStatusController.add(_clientStatus(uplink: 100, downlink: 200));
    await pumpEventQueue();

    expect(bloc.state.clientStatus?.uplink, 100);
    expect(bloc.state.clientStatus?.downlink, 200);
  });

  test('安卓连接中取消：没有回音要等，马上再连又失败时照常记连接失败', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final bloc = await createInitializedBloc();
    fake.proxyStateController.add(const ProxyStarting());
    await pumpEventQueue();
    bloc.add(const VpnStopRequested());
    await pumpEventQueue();
    expect(fake.calls, contains('stopVpn'));
    fake.proxyStateController
      ..add(const ProxyStopping())
      ..add(const ProxyStopped());
    await pumpEventQueue();
    expect(bloc.state.failure, isNull);
    bloc.add(const VpnStartRequested());
    await pumpEventQueue();
    fake.proxyStateController
      ..add(const ProxyStarting())
      ..add(const ProxyStopping())
      ..add(const ProxyStopped(errMessage: 'boom'));
    await pumpEventQueue();
    expect(bloc.state.proxyState, isA<ProxyStopped>());
    expect(bloc.state.failure, VpnErrorKind.other);
  });

  group('桌面连接中取消', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.windows);
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    Future<(VpnBloc, List<Object?>)> cancelled() async {
      final bloc = await createInitializedBloc();
      fake.proxyStateController.add(const ProxyStarting());
      await pumpEventQueue();
      final errors = <Object?>[];
      final sub = bloc.stream.listen((s) => errors.add(s.error));
      addTearDown(sub.cancel);
      bloc.add(const VpnStopRequested());
      await pumpEventQueue();
      expect(fake.calls, contains('stopVpn'));
      return (bloc, errors);
    }

    test('被打断的那一次启动随后报的错不算连接失败，也不弹提示（先停下、后到错误）', () async {
      final (bloc, errors) = await cancelled();
      fake.proxyStateController
        ..add(const ProxyStopping())
        ..add(const ProxyStopped())
        ..add(const ProxyStopped(errMessage: 'start failed: sing-box exited: signal'));
      await pumpEventQueue();
      expect(bloc.state.proxyState, isA<ProxyStopped>());
      expect(bloc.state.failure, isNull);
      expect(errors.where((e) => e != null), isEmpty);
    });

    test('错误先到、停下后到：同样不算、不弹', () async {
      final (bloc, errors) = await cancelled();
      fake.proxyStateController
        ..add(const ProxyStopping())
        ..add(const ProxyStopped(errMessage: 'start failed: sing-box exited: signal'))
        ..add(const ProxyStopped());
      await pumpEventQueue();
      expect(bloc.state.failure, isNull);
      expect(errors.where((e) => e != null), isEmpty);
    });

    test('取消没有赶上、还是连上了：再发一次停止', () async {
      final (bloc, _) = await cancelled();
      fake.proxyStateController
        ..add(const ProxyStopped())
        ..add(const ProxyStarted());
      await pumpEventQueue();
      expect(fake.calls.where((c) => c == 'stopVpn'), hasLength(2));
      // 只补一次：之后再连上是新的一次连接
      fake.proxyStateController
        ..add(const ProxyStopped())
        ..add(const ProxyStarting())
        ..add(const ProxyStarted());
      await pumpEventQueue();
      expect(fake.calls.where((c) => c == 'stopVpn'), hasLength(2));
      expect(bloc.state.proxyState, isA<ProxyStarted>());
    });

    test('取消以后重新连接：被打断的那一次的错先到，之后这一次的失败照常记', () async {
      final (bloc, _) = await cancelled();
      fake.proxyStateController
        ..add(const ProxyStopped())
        ..add(const ProxyStopped(errMessage: 'start failed: sing-box exited: signal'));
      await pumpEventQueue();
      bloc.add(const VpnStartRequested());
      await pumpEventQueue();
      fake.proxyStateController
        ..add(const ProxyStarting())
        ..add(const ProxyStopped(errMessage: 'boom'));
      await pumpEventQueue();
      expect(bloc.state.failure, VpnErrorKind.other);
    });

    test('取消以后只收到不带错误的已停止，重新连接又失败：记下失败和原因，回到已停止', () async {
      final (bloc, _) = await cancelled();
      fake.proxyStateController
        ..add(const ProxyStopping())
        ..add(const ProxyStopped());
      await pumpEventQueue();
      bloc.add(const VpnStartRequested());
      await pumpEventQueue();
      fake.proxyStateController
        ..add(const ProxyStarting())
        ..add(const ProxyStopped(errMessage: 'boom'));
      await pumpEventQueue();
      expect(bloc.state.proxyState, isA<ProxyStopped>(), reason: '新的一次失败，不能停在连接中');
      expect(bloc.state.failure, VpnErrorKind.other);
      expect(bloc.state.failureDetail, 'boom');
    });

    test('取消以后只收到不带错误的已停止，重新连接连上了：不补停止', () async {
      final (bloc, _) = await cancelled();
      fake.proxyStateController
        ..add(const ProxyStopping())
        ..add(const ProxyStopped());
      await pumpEventQueue();
      bloc.add(const VpnStartRequested());
      await pumpEventQueue();
      fake.proxyStateController
        ..add(const ProxyStarting())
        ..add(const ProxyStarted());
      await pumpEventQueue();
      expect(bloc.state.proxyState, isA<ProxyStarted>());
      expect(fake.calls.where((c) => c == 'stopVpn'), hasLength(1));
    });

    test('取消以后重新连接，又取消：迟到的报错不算失败，也不弹提示', () async {
      final (bloc, errors) = await cancelled();
      fake.proxyStateController
        ..add(const ProxyStopping())
        ..add(const ProxyStopped());
      await pumpEventQueue();
      bloc.add(const VpnStartRequested());
      await pumpEventQueue();
      fake.proxyStateController.add(const ProxyStarting());
      await pumpEventQueue();
      bloc.add(const VpnStopRequested());
      await pumpEventQueue();
      fake.proxyStateController
        ..add(const ProxyStopping())
        ..add(const ProxyStopped())
        ..add(const ProxyStopped(errMessage: 'start failed: sing-box exited: signal'));
      await pumpEventQueue();
      expect(bloc.state.proxyState, isA<ProxyStopped>());
      expect(bloc.state.failure, isNull);
      expect(errors.where((e) => e != null), isEmpty);
    });

    test('取消以后马上重新连接，被打断的那一次的错这时才到：不算这一次的失败，状态不动；连上以后不补停止', () async {
      // Windows 插件重新启动时就作废上一次，不会有这个顺序
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final (bloc, errors) = await cancelled();
      fake.proxyStateController.add(const ProxyStopped());
      await pumpEventQueue();
      bloc.add(const VpnStartRequested());
      await pumpEventQueue();
      fake.proxyStateController
        ..add(const ProxyStarting())
        ..add(const ProxyStopped(errMessage: 'start failed: sing-box exited: signal'));
      await pumpEventQueue();
      expect(bloc.state.proxyState, isA<ProxyStarting>());
      expect(bloc.state.failure, isNull);
      expect(errors.where((e) => e != null), isEmpty);
      fake.proxyStateController.add(const ProxyStarted());
      await pumpEventQueue();
      expect(bloc.state.proxyState, isA<ProxyStarted>());
      expect(fake.calls.where((c) => c == 'stopVpn'), hasLength(1));
    });

    test('被打断的那一次一直没有回音：过了时限以后不再等，之后的失败照常记，连上也不补停止', () async {
      var now = DateTime(2000);
      final bloc = VpnBloc(singBox: fake, clock: () => now);
      addTearDown(bloc.close);
      bloc.add(const VpnInitRequested());
      await pumpEventQueue();
      fake.proxyStateController.add(const ProxyStarting());
      await pumpEventQueue();
      bloc.add(const VpnStopRequested());
      await pumpEventQueue();
      fake.proxyStateController.add(const ProxyStopped());
      await pumpEventQueue();
      now = now.add(const Duration(seconds: 31));
      fake.proxyStateController.add(const ProxyStarted());
      await pumpEventQueue();
      expect(fake.calls.where((c) => c == 'stopVpn'), hasLength(1));
      fake.proxyStateController.add(const ProxyStopped(errMessage: 'boom'));
      await pumpEventQueue();
      expect(bloc.state.failure, VpnErrorKind.other);
    });

    test('取消以后 startVpn 才抛错：不记、不提示', () async {
      final bloc = await createInitializedBloc();
      final gate = Completer<void>();
      fake.startGate = gate;
      bloc.add(const VpnStartRequested());
      await pumpEventQueue();
      fake.proxyStateController.add(const ProxyStarting());
      await pumpEventQueue();
      final errors = <Object?>[];
      final sub = bloc.stream.listen((s) => errors.add(s.error));
      addTearDown(sub.cancel);
      bloc.add(const VpnStopRequested());
      await pumpEventQueue();
      fake.proxyStateController.add(const ProxyStopped());
      await pumpEventQueue();
      gate.completeError(StateError('interrupted'));
      await pumpEventQueue();
      expect(bloc.state.failure, isNull);
      expect(errors.where((e) => e != null), isEmpty);
    });

    test('已连接时断开：不受影响，断开途中的错误照旧只弹提示', () async {
      final bloc = await createInitializedBloc();
      fake.proxyStateController.add(const ProxyStarted());
      await pumpEventQueue();
      bloc.add(const VpnStopRequested());
      await pumpEventQueue();
      fake.proxyStateController
        ..add(const ProxyStopping())
        ..add(const ProxyStopped(errMessage: 'stop failed'));
      await pumpEventQueue();
      expect(bloc.state.error, 'stop failed');
      expect(bloc.state.failure, isNull);
    });
  });

  group('流量状态', () {
    test('不看时停止监听，再看时接着收；连接状态不受影响', () async {
      final bloc = await createInitializedBloc();
      expect(fake.clientStatusController.hasListener, isTrue);

      bloc.add(const VpnTrafficWatchChanged(false));
      await pumpEventQueue();
      expect(fake.clientStatusController.hasListener, isFalse);
      fake.proxyStateController.add(const ProxyStarted());
      await pumpEventQueue();
      expect(bloc.state.proxyState, isA<ProxyStarted>());

      bloc.add(const VpnTrafficWatchChanged(true));
      await pumpEventQueue();
      fake.clientStatusController.add(_clientStatus());
      fake.clientStatusController.add(_clientStatus(uplink: 100));
      await pumpEventQueue();
      expect(bloc.state.clientStatus?.uplink, 100);
    });

    test('连着时重新接收：内核先发的那条 0 不显示，网速不会先变成 0', () async {
      final bloc = await createInitializedBloc();
      fake.proxyStateController.add(const ProxyStarted());
      fake.clientStatusController.add(_clientStatus(downlink: 500));
      await pumpEventQueue();
      final seen = <int>[];
      final sub = bloc.stream.listen((s) => seen.add(s.clientStatus!.downlink));
      addTearDown(sub.cancel);

      bloc.add(const VpnTrafficWatchChanged(false));
      await pumpEventQueue();
      bloc.add(const VpnTrafficWatchChanged(true));
      await pumpEventQueue();
      fake.clientStatusController.add(_clientStatus());
      await pumpEventQueue();
      expect(bloc.state.clientStatus?.downlink, 500);

      fake.clientStatusController.add(_clientStatus(downlink: 800));
      await pumpEventQueue();
      expect(seen, [800]);
      // 之后真的没有流量，照样显示 0
      fake.clientStatusController.add(_clientStatus());
      await pumpEventQueue();
      expect(bloc.state.clientStatus?.downlink, 0);
    });

    test('没连接时重新接收：之后连上，第一条就用', () async {
      final bloc = await createInitializedBloc();
      bloc
        ..add(const VpnTrafficWatchChanged(false))
        ..add(const VpnTrafficWatchChanged(true));
      await pumpEventQueue();
      fake.proxyStateController.add(const ProxyStarted());
      fake.clientStatusController.add(_clientStatus());
      await pumpEventQueue();
      expect(bloc.state.clientStatus?.downlink, 0);
    });

    test('马上又回来：仍在监听；重复通知不会多监听一次', () async {
      final bloc = await createInitializedBloc();
      bloc
        ..add(const VpnTrafficWatchChanged(false))
        ..add(const VpnTrafficWatchChanged(true))
        ..add(const VpnTrafficWatchChanged(true));
      await pumpEventQueue();
      final seen = <int>[];
      final sub = bloc.stream.listen((s) => seen.add(s.clientStatus!.uplink));
      addTearDown(sub.cancel);
      fake.clientStatusController.add(_clientStatus(uplink: 100));
      await pumpEventQueue();
      expect(seen, [100]);

      bloc.add(const VpnTrafficWatchChanged(false));
      await pumpEventQueue();
      expect(fake.clientStatusController.hasListener, isFalse);
    });

    test('初始化之前就已经不看：初始化时不监听', () async {
      final bloc = VpnBloc(singBox: fake);
      addTearDown(bloc.close);
      bloc
        ..add(const VpnTrafficWatchChanged(false))
        ..add(const VpnInitRequested());
      await pumpEventQueue();
      expect(fake.clientStatusController.hasListener, isFalse);
      expect(fake.proxyStateController.hasListener, isTrue);
    });
  });

  group('failure：只有连接失败才记', () {
    test('启动失败（连接中 → 带 errMessage 的已停止）：记下类别；error 清掉以后还在；再开始连接才清', () async {
      final bloc = await createInitializedBloc();
      fake.proxyStateController
        ..add(const ProxyStarting())
        ..add(const ProxyStopped(errMessage: 'initial rule-set: geoip: Get "x": timeout'));
      await pumpEventQueue();
      expect(bloc.state.failure, VpnErrorKind.ruleSetDownload);
      expect(bloc.state.error, isNotNull);

      fake.groupController.add([]);
      await pumpEventQueue();
      expect(bloc.state.error, isNull);
      expect(bloc.state.failure, VpnErrorKind.ruleSetDownload);
      expect(bloc.state.failureDetail, 'initial rule-set: geoip: Get "x": timeout');

      fake.proxyStateController.add(const ProxyStopped());
      await pumpEventQueue();
      expect(bloc.state.failure, VpnErrorKind.ruleSetDownload);

      fake.proxyStateController.add(const ProxyStarting());
      await pumpEventQueue();
      expect(bloc.state.failure, isNull);
      expect(bloc.state.failureDetail, isNull);
    });

    test('启动失败经由断开中（macOS：连接中 → 断开中 → 带 errMessage 的已停止）：仍记为连接失败', () async {
      final bloc = await createInitializedBloc();
      const err = 'listen tcp 127.0.0.1:8890: bind: address already in use';
      fake.proxyStateController
        ..add(const ProxyStarting())
        ..add(const ProxyStopping())
        ..add(const ProxyStopped(errMessage: err));
      await pumpEventQueue();
      expect(bloc.state.error, err);
      expect(bloc.state.failure, VpnErrorKind.other);
      expect(bloc.state.errorIsFailure, isTrue);
    });

    test('运行中内核自己停了（已连接 → 带 errMessage 的已停止）：记', () async {
      final bloc = await createInitializedBloc();
      fake.proxyStateController
        ..add(const ProxyStarted())
        ..add(const ProxyStopped(errMessage: 'boom'));
      await pumpEventQueue();
      expect(bloc.state.failure, VpnErrorKind.other);
    });

    test('生效的配置连上也不能上网：不去连，写成连接失败和原因', () async {
      String? reason = 'no tun inbound in the config';
      final bloc = VpnBloc(singBox: fake, whyNotStart: () async => reason);
      addTearDown(bloc.close);
      bloc.add(const VpnInitRequested());
      await pumpEventQueue();
      bloc.add(const VpnStartRequested());
      await pumpEventQueue();
      expect(fake.calls, isNot(contains('startVpn')));
      expect(bloc.state.failure, VpnErrorKind.other);
      expect(bloc.state.errorIsFailure, isTrue);
      expect('${bloc.state.error}', contains(reason));

      reason = null;
      bloc.add(const VpnStartRequested());
      await pumpEventQueue();
      expect(fake.calls, contains('startVpn'));
    });

    test('startVpn 抛错（没给 VPN 权限）：记；连拒两次都报出错误（手机上是播报，宽屏是提示条）', () async {
      final bloc = await createInitializedBloc();
      fake.startError = Exception('PlatformException(VPN_PERMISSION_DENIED, denied, null, null)');
      final errors = <Object?>[];
      final sub = bloc.stream.listen((s) => errors.add(s.error));
      bloc.add(const VpnStartRequested());
      await pumpEventQueue();
      expect(bloc.state.failure, VpnErrorKind.permissionDenied);
      fake.groupController.add([]);
      await pumpEventQueue();
      bloc.add(const VpnStartRequested());
      await pumpEventQueue();
      await sub.cancel();
      expect(errors.where((e) => e != null), hasLength(2));
      expect(bloc.state.failure, VpnErrorKind.permissionDenied);
    });

    test('用户断开以后，迟到的命令报错：提示条照弹，不算连接失败', () async {
      final bloc = await createInitializedBloc();
      fake.proxyStateController
        ..add(const ProxyStarted())
        ..add(const ProxyStopping())
        ..add(const ProxyStopped());
      await pumpEventQueue();
      fake.throwOnUrlTest = true;
      bloc.add(const VpnUrlTest('proxy'));
      await pumpEventQueue();
      expect(bloc.state.error, isNotNull);
      expect(bloc.state.failure, isNull);
    });

    test('已停止时 stopVpn 抛错：不算连接失败', () async {
      final bloc = await createInitializedBloc();
      fake.throwOnStop = true;
      bloc.add(const VpnStopRequested());
      await pumpEventQueue();
      expect(bloc.state.error, isNotNull);
      expect(bloc.state.failure, isNull);
    });

    test('断开本身失败（断开中 → 带 errMessage 的已停止）：提示条照弹，不算连接失败', () async {
      final bloc = await createInitializedBloc();
      fake.proxyStateController
        ..add(const ProxyStarted())
        ..add(const ProxyStopping())
        ..add(const ProxyStopped(errMessage: 'stop failed'));
      await pumpEventQueue();
      expect(bloc.state.error, 'stop failed');
      expect(bloc.state.failure, isNull);
    });

    test('没初始化就发命令：不算连接失败', () async {
      final bloc = VpnBloc(singBox: fake);
      addTearDown(bloc.close);
      bloc.add(const VpnClashModeChanged('rule'));
      await pumpEventQueue();
      expect(bloc.state.error, isNotNull);
      expect(bloc.state.failure, isNull);
    });

    test('VpnFailureCleared：清掉（换订阅、删订阅时发）', () async {
      final bloc = await createInitializedBloc();
      fake.proxyStateController
        ..add(const ProxyStarting())
        ..add(const ProxyStopped(errMessage: 'boom'));
      await pumpEventQueue();
      expect(bloc.state.failure, isNotNull);
      bloc.add(const VpnFailureCleared());
      await pumpEventQueue();
      expect(bloc.state.failure, isNull);
      expect(bloc.state.failureDetail, isNull);
    });
  });

  test('异常停止把 errMessage 原样写入 error', () async {
    final bloc = await createInitializedBloc();

    fake.proxyStateController.add(const ProxyStopped(errMessage: '内核启动失败'));
    await pumpEventQueue();

    expect(bloc.state.error, '内核启动失败');
  });

  group('分组', () {
    List<ClientGroup> groups({String selected = 'a', int delay = 80, List<String> nodes = const ['a', 'b']}) => [
      ClientGroup(
        tag: 'proxy',
        type: 'selector',
        selectable: true,
        selected: selected,
        isExpand: false,
        items: [
          for (final node in nodes) ClientGroupItem(tag: node, type: 'trojan', urlTestTime: 1000, urlTestDelay: delay),
        ],
      ),
    ];

    late VpnBloc bloc;
    late List<VpnState> states;
    Future<void> receive(List<ClientGroup> value) async {
      fake.groupController.add(value);
      await pumpEventQueue();
    }

    setUp(() async {
      bloc = await createInitializedBloc();
      fake.proxyStateController.add(const ProxyStarted());
      await receive(groups());
      states = [];
      final sub = bloc.stream.listen(states.add);
      addTearDown(sub.cancel);
    });

    test('Windows 上插件每秒拉一次分组：内容没变就不算变化，界面不用跟着重画', () async {
      await receive(groups());
      await receive(groups());
      expect(states, isEmpty);
    });

    test('选中的节点、延迟、成员变了，照样更新', () async {
      await receive(groups(selected: 'b'));
      expect(states.last.groups!.single.selected, 'b');
      await receive(groups(selected: 'b', delay: 90));
      expect(states.last.groups!.single.items!.first.urlTestDelay, 90);
      await receive(groups(selected: 'b', delay: 90, nodes: ['a', 'b', 'c']));
      expect(states.last.groups!.single.items, hasLength(3));
      await receive([...groups(selected: 'b', delay: 90, nodes: ['a', 'b', 'c']), ...groups()]);
      expect(states.last.groups, hasLength(2));
      expect(states, hasLength(4));
    });

    test('断开重连后内容相同的分组照样送到', () async {
      fake.proxyStateController.add(const ProxyStopped());
      await pumpEventQueue();
      expect(bloc.state.groups, isNull);
      fake.proxyStateController.add(const ProxyStarted());
      await receive(groups());
      expect(bloc.state.groups, hasLength(1));
    });

    test('内核重启没经过已停止：新连接的第一份分组内容相同也要送到，之后的才跳过', () async {
      fake.proxyStateController.add(const ProxyStarting());
      fake.proxyStateController.add(const ProxyStarted());
      await pumpEventQueue();
      final old = bloc.state.groups;
      expect(old, isNotNull);
      await receive(groups());
      expect(identical(bloc.state.groups, old), isFalse, reason: '还是上一次连接的那份，自动选择组就不会测速');
      states.clear();
      await receive(groups());
      expect(states, isEmpty);
    });

    test('内核重启途中收到过分组（Windows 上照常每秒拉）：连上后的第一份仍要送到', () async {
      fake.proxyStateController.add(const ProxyStarting());
      await receive(groups());
      fake.proxyStateController.add(const ProxyStarted());
      await pumpEventQueue();
      final old = bloc.state.groups;
      await receive(groups());
      expect(identical(bloc.state.groups, old), isFalse, reason: '还是重启途中那份，自动选择组就不会测速');
    });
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

  test('已有状态后命令失败仍通知监听者', () async {
    final bloc = await createInitializedBloc();
    // 先产生一次 emit，使 bloc 的 _emitted 为 true（之后的相等状态会被去重）
    fake.proxyStateController.add(const ProxyStarted());
    await pumpEventQueue();

    final errors = <Object?>[];
    final sub = bloc.stream.listen((s) => errors.add(s.error));
    addTearDown(sub.cancel);

    fake.throwOnStop = true;
    bloc.add(const VpnStopRequested());
    await pumpEventQueue();

    expect(errors, contains(isA<StateError>()));
  });

  test('慢命令不阻塞后续命令（保持旧 fire-and-forget 语义）', () async {
    final blocking = _BlockingStopSingBox();
    final bloc = VpnBloc(singBox: blocking);
    addTearDown(bloc.close);
    bloc.add(const VpnInitRequested());
    await pumpEventQueue();

    bloc.add(const VpnStopRequested()); // stopVpn 挂起不返回
    bloc.add(const VpnStartRequested());
    await pumpEventQueue();

    // 旧的 riverpod 实现由 UI fire-and-forget 调用，慢命令不会挡住后续命令
    expect(blocking.calls, contains('startVpn'));
    blocking.stopCompleter.complete();
    await pumpEventQueue();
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

ClientClashMode _clashMode(String currentMode) =>    ClientClashMode(modes: const ['rule', 'global'], currentMode: currentMode);

ClientGroup _group(String tag) => ClientGroup(
  tag: tag,
  type: 'selector',
  selectable: true,
  selected: 'direct',
  isExpand: false,
);

ClientStatus _clientStatus({int uplink = 0, int downlink = 0, int downlinkTotal = 0}) => ClientStatus(
  memory: 0,
  goroutines: 0,
  connectionsIn: 0,
  connectionsOut: 0,
  trafficAvailable: true,
  uplink: uplink,
  downlink: downlink,
  uplinkTotal: 0,
  downlinkTotal: downlinkTotal,
);

/// stopVpn 挂起不返回的插件替身，用于验证命令不阻塞事件队列。
class _BlockingStopSingBox extends FakeFlutterSingBox {
  final stopCompleter = Completer<void>();

  @override
  Future<void> stopVpn() async {
    calls.add('stopVpn');
    await stopCompleter.future;
  }
}
