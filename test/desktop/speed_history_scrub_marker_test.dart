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

/// 曲线这一帧画了什么：描边的那条线，和每一个圆（圆心、半径）。
({Path? stroke, List<(Offset, double)> circles}) _painted(WidgetTester tester) {
  Path? stroke;
  final circles = <(Offset, double)>[];
  expect(
    tester.renderObject(find.descendant(of: find.byKey(const ValueKey('wave')), matching: find.byType(CustomPaint))),
    paints..everything((Symbol method, List<dynamic> args) {
      if (method == #drawPath && (args[1] as Paint).style == PaintingStyle.stroke) stroke = args[0] as Path;
      if (method == #drawCircle) circles.add((args[0] as Offset, args[1] as double));
      return true;
    }),
  );
  return (stroke: stroke, circles: circles);
}

/// 描边的线上最高的那个点的横坐标。
double _peakX(Path stroke) {
  var best = Offset.infinite;
  for (final metric in stroke.computeMetrics()) {
    for (var d = 0.0; d <= metric.length; d += 0.05) {
      final p = metric.getTangentForOffset(d)!.position;
      if (p.dy < best.dy) best = p;
    }
  }
  return best.dx;
}

/// 鼠标停着的那一秒的标记：圆点落在画出来的那个样本点上，曲线在滑的时候也是。
void main() {
  testWidgets('新的一秒滑进来：旧的点匀速往左走一格，走满一秒', (tester) async {
    final tickSecond = await _start(tester);
    for (final down in [0, 5 * _mb, 0]) {
      await tickSecond(down);
      await tester.pump(const Duration(seconds: 2));
    }
    final wave = tester.getRect(find.byKey(const ValueKey('wave')));
    final head = wave.width - SpeedHistory.waveTail;
    final step = head / (SpeedSamples.capacity - 1);
    await tickSecond(0);
    await tester.pump();
    // 尖峰最后落在两秒前的格子上；滑动中离它还差 (1 - 经过的比例) 格
    for (final ms in [250, 500, 750]) {
      await tester.pump(const Duration(milliseconds: 250));
      final x = _peakX(_painted(tester).stroke!);
      expect(x - (head - 2 * step), closeTo((1 - ms / 1000) * step, 1.5), reason: '$ms ms');
    }
    await tester.pump(const Duration(seconds: 2));
    expect(_peakX(_painted(tester).stroke!), closeTo(head - 2 * step, 0.1));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('新的一秒滑进来的过程中：标记的圆点跟着曲线上的那个点走', (tester) async {
    final tickSecond = await _start(tester);
    // 一个尖峰：曲线上最高的点就是这一秒
    for (final down in [0, 5 * _mb, 0]) {
      await tickSecond(down);
      await tester.pump(const Duration(seconds: 2));
    }
    final wave = tester.getRect(find.byKey(const ValueKey('wave')));
    final head = wave.width - SpeedHistory.waveTail;
    final step = head / (SpeedSamples.capacity - 1);
    // 停在两秒前的位置：下一秒来了以后，那里就是尖峰
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(Offset(wave.left + head - 2 * step, wave.center.dy));
    await tester.pump();
    expect(LiveTraffic.scrub.value, 2);
    await tickSecond(0);
    // 滑动从下一帧开始计时：再过 0.15 秒，还在滑（一次滑满一秒）
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    double markX() => _painted(tester).circles.singleWhere((c) => c.$2 == 4).$1.dx;
    final sliding = _peakX(_painted(tester).stroke!);
    // 还在滑：曲线上的点还没到格子上
    expect((sliding - (head - 2 * step)).abs(), greaterThan(2));
    expect(markX(), closeTo(sliding, 1), reason: '滑动中标记的圆点应在曲线的样本点上');
    // 滑完：和格子对齐
    await tester.pump(const Duration(seconds: 2));
    final settled = _peakX(_painted(tester).stroke!);
    expect(settled, closeTo(head - 2 * step, 0.1));
    expect(markX(), (head - 2 * step).roundToDouble() + 0.5);
    debugDefaultTargetPlatformOverride = null;
  });
}
