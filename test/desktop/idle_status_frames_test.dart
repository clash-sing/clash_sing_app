import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc_provider.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/main/destop/main_page_desktop.dart' show desktopSettingsRequest;
import '../helpers/recording_vpn_bloc.dart';
import '../ui/home/desktop_home_rig.dart';
import '../ui/main/shell_rig.dart';

/// 内存、协程数、连接数每秒都在变，界面上不写它们。
ClientStatus _status(int second, {int down = 0, int up = 0, int total = 5 << 20}) => ClientStatus(
  memory: 1000 + second,
  goroutines: 20 + second,
  connectionsIn: second,
  connectionsOut: second,
  trafficAvailable: true,
  uplink: up,
  downlink: down,
  uplinkTotal: total,
  downlinkTotal: total,
);

/// Windows 上每一帧都要重画整个窗口。内核每秒推一次状态，界面上写的东西没变时一帧也不该要。
void main() {
  var now = DateTime(2030, 1, 1, 12);

  setUp(() {
    SettingsStorage.mockInit();
    now = DateTime(2030, 1, 1, 12);
    LiveTraffic.clock = () => now;
    LiveTraffic.fresh.value = false;
    LiveTraffic.scrub.value = null;
    LiveTraffic.since.value = null;
  });
  tearDown(() {
    LiveTraffic.clock = DateTime.now;
    LiveTraffic.fresh.value = false;
    LiveTraffic.scrub.value = null;
    LiveTraffic.since.value = null;
  });

  /// 推一次状态，把它要的帧都画完，返回画了几帧。
  Future<int> push(WidgetTester tester, void Function(VpnState) emit, VpnState from, ClientStatus status) async {
    final next = from.copyWith(proxyState: const ProxyStarted(), clientStatus: status);
    LiveTraffic.track(from, next);
    emit(next);
    var frames = 0;
    for (var i = 0; i < 60; i++) {
      await tester.binding.delayed(const Duration(microseconds: 16667));
      if (!tester.binding.hasScheduledFrame) continue;
      frames++;
      await tester.pump();
    }
    now = now.add(const Duration(seconds: 1));
    return frames;
  }

  /// 真的桌面主页，刚看到这一次连接的开始。
  Future<RecordingVpnBloc> home(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1100, 760);
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig();
    addTearDown(rig.dispose);
    LiveTraffic.track(const VpnState(proxyState: ProxyStarting()), connectedState());
    rig.vpn.push(connectedState());
    await tester.pumpWidget(rig.page());
    await tester.pumpAndSettle();
    return rig.vpn;
  }

  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  testWidgets('主页连着、没有流量：内核照样每秒推状态，一帧也不画', (tester) async {
    final vpn = await home(tester);
    for (var s = 0; s < 3; s++) {
      await push(tester, vpn.push, vpn.state, _status(s));
    }
    expect(find.text('↓ 5.0 MB  ↑ 5.0 MB'), findsOneWidget);
    for (var s = 3; s < 8; s++) {
      expect(await push(tester, vpn.push, vpn.state, _status(s)), 0, reason: '第 $s 秒');
    }
  }, variant: windows);

  testWidgets('主页零星流量：读数变了才画，一次只画一帧，写的是新的数', (tester) async {
    final vpn = await home(tester);
    for (var s = 0; s < 3; s++) {
      await push(tester, vpn.push, vpn.state, _status(s));
    }
    expect(await push(tester, vpn.push, vpn.state, _status(3, down: 1536, up: 512)), 1);
    expect(find.textContaining('1.5', findRichText: true), findsOneWidget);
    // 多了几个字节，写出来还是 1.5 KB
    expect(await push(tester, vpn.push, vpn.state, _status(4, down: 1540, up: 512)), 0);
    expect(await push(tester, vpn.push, vpn.state, _status(5)), 1);
    expect(find.textContaining('1.5', findRichText: true), findsNothing);
  }, variant: windows);

  testWidgets('主页没有流量时，「本次」的时长照样跟着走', (tester) async {
    final vpn = await home(tester);
    await push(tester, vpn.push, vpn.state, _status(0));
    now = now.add(const Duration(minutes: 5));
    expect(await push(tester, vpn.push, vpn.state, _status(1)), 1);
    expect(find.textContaining('5 分钟'), findsOneWidget);
  }, variant: windows);

  testWidgets('别的页面上，侧栏的网速没变就不画；变了画一帧', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    final page = DesktopHomeRig();
    addTearDown(page.dispose);
    await rig.pump(tester, width: 1100, proxies: page.proxies);
    rig.vpn.push(connectedState());
    await tester.pumpAndSettle();
    desktopSettingsRequest.value++;
    await tester.pumpAndSettle();
    for (var s = 0; s < 3; s++) {
      await push(tester, rig.vpn.push, rig.vpn.state, _status(s));
    }
    expect(find.textContaining('0 B/s', findRichText: true), findsWidgets);
    for (var s = 3; s < 6; s++) {
      expect(await push(tester, rig.vpn.push, rig.vpn.state, _status(s)), 0, reason: '第 $s 秒');
    }
    expect(await push(tester, rig.vpn.push, rig.vpn.state, _status(6, down: 3 << 20)), 1);
    expect(find.textContaining('3.0 MB/s', findRichText: true), findsOneWidget);
  }, variant: windows);

  testWidgets('流量状态以外的变化照常通知界面', (tester) async {
    final vpn = RecordingVpnBloc();
    addTearDown(vpn.close);
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    await tester.pumpWidget(
      VpnBlocProvider.value(
        value: vpn,
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Builder(
            builder: (context) => Text('${context.select<VpnBloc, ProxyState>((b) => b.state.proxyState).runtimeType}'),
          ),
        ),
      ),
    );
    vpn.push(vpn.state.copyWith(clientStatus: _status(0)));
    // 状态和连接状态一起变：不能因为流量状态也变了就漏掉
    vpn.push(VpnState(proxyState: const ProxyStopping(), clientStatus: _status(1)));
    await tester.pump();
    await tester.pump();
    expect(find.text('ProxyStopping'), findsOneWidget);
  });
}
