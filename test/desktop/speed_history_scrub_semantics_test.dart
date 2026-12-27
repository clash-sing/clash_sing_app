import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc_provider.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/noop_flutter_sing_box.dart';

class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc() : super(singBox: NoopFlutterSingBox());

  // ignore: invalid_use_of_visible_for_testing_member
  void push(VpnState s) => emit(s);
}

ClientStatus _status({required int down, required int up}) => ClientStatus(
  memory: 0,
  goroutines: 0,
  connectionsIn: 0,
  connectionsOut: 0,
  trafficAvailable: true,
  uplink: up,
  downlink: down,
  uplinkTotal: 0,
  downlinkTotal: 0,
);

const _mb = 1048576;

/// 读数和曲线叠在一起，宽 600；曲线高 48。
Widget _app(VpnBloc vpn) => VpnBlocProvider.value(
  value: vpn,
  child: MaterialApp(
    theme: lightTheme,
    locale: const Locale('zh'),
    localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: S.supportedLocales,
    home: const Scaffold(
      body: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 600,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SpeedHistory(hero: true),
              SizedBox(
                height: 48,
                child: SpeedHistory.wave(key: ValueKey('wave'), fill: Color(0xFFFFFFFF), line: Color(0xFF2F5BE0)),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
);

/// 建好界面，返回一个「来一秒新数」的函数。
Future<Future<void> Function(int down)> _start(WidgetTester tester) async {
  final vpn = _FakeVpnBloc();
  addTearDown(vpn.close);
  LiveTraffic.fresh.value = false;
  LiveTraffic.scrub.value = null;
  addTearDown(() {
    LiveTraffic.fresh.value = false;
    LiveTraffic.scrub.value = null;
  });
  debugDefaultTargetPlatformOverride = TargetPlatform.windows;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  var state = VpnState(proxyState: const ProxyStarted(), clientStatus: _status(down: 0, up: 0));
  vpn.push(state);
  await tester.pumpWidget(_app(vpn));
  return (int down) async {
    final next = VpnState(proxyState: const ProxyStarted(), clientStatus: _status(down: down, up: 2048));
    LiveTraffic.track(state, next);
    vpn.push(next);
    state = next;
    await tester.pump();
  };
}

/// 鼠标停在曲线的某一秒上：读屏读到的和画面写的是同一秒。
void main() {
  testWidgets('停在两秒前：语义标签是那一秒的速度和「2 秒前」；移开以后回到此刻', (tester) async {
    final semantics = tester.ensureSemantics();
    final tickSecond = await _start(tester);
    for (final mb in [1, 3, 5]) {
      await tickSecond(mb * _mb);
    }
    String label() => tester.getSemantics(find.bySemanticsLabel(RegExp('下载每秒'))).label;
    expect(label(), contains('5.0 MB'));
    final wave = tester.getRect(find.byKey(const ValueKey('wave')));
    final step = (wave.width - SpeedHistory.waveTail) / (SpeedSamples.capacity - 1);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(Offset(wave.right - SpeedHistory.waveTail - 2 * step, wave.center.dy));
    await tester.pump();
    expect(LiveTraffic.scrub.value, 2);
    expect(label(), contains('1.0 MB'), reason: '停在两秒前时，语义标签应是那一秒的速度');
    expect(label(), isNot(contains('5.0 MB')), reason: '停在两秒前时，语义标签不应是此刻的速度');
    expect(label(), contains('2 秒前'), reason: '「几秒前」应并在读数的语义标签里');
    expect(find.bySemanticsLabel('2 秒前'), findsNothing, reason: '「几秒前」不应另成一个语义节点');
    // 画面上那一行还在
    expect(find.text('2 秒前'), findsOneWidget);
    await mouse.moveTo(const Offset(700, 400));
    await tester.pump();
    expect(LiveTraffic.scrub.value, isNull);
    expect(label(), contains('5.0 MB'));
    expect(label(), isNot(contains('秒前')));
    semantics.dispose();
    debugDefaultTargetPlatformOverride = null;
  });
}
