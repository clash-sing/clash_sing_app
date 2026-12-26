import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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
Widget _app(VpnBloc vpn) => BlocProvider<VpnBloc>.value(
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

/// 曲线还在不在滑：再过 120 毫秒，描的线换了样子。平稳时每挪一个像素才画一帧（约 100 毫秒），
/// 不能看有没有排着的帧。
Future<bool> _moving(WidgetTester tester) async {
  final before = _painted(tester).stroke!.getBounds();
  await tester.pump(const Duration(milliseconds: 120));
  return _painted(tester).stroke!.getBounds() != before;
}

/// 有没有排着的帧：先不画帧、越过一个最长的出帧间隔再看。滑动开始时第一帧马上画掉，
/// 之后的帧要等定时器到期才排上，刚画完就看看不出滑动有没有开始。
Future<bool> _framePending(WidgetTester tester) async {
  await tester.binding.delayed(const Duration(milliseconds: 200));
  return tester.binding.hasScheduledFrame;
}

/// 曲线的右端点（「此刻」那个圆点）的高度对应最新的一秒，只有一个样本时也是。
void main() {
  // 曲线高 48：基线在 46.5
  const base = 48 - 1.5;
  Offset? nowDot(WidgetTester tester) =>
      _painted(tester).circles.where((c) => c.$2 == 3.6).map((c) => c.$1).firstOrNull;

  testWidgets('没有样本：贴着基线的一条平线，不画圆点', (tester) async {
    await _start(tester);
    await tester.pump();
    final painted = _painted(tester);
    expect(painted.stroke!.getBounds().top, base);
    expect(painted.stroke!.getBounds().bottom, base);
    expect(nowDot(tester), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('只有一个 1 MB/s 的样本：右端点不在基线上，线连到它', (tester) async {
    final tickSecond = await _start(tester);
    await tickSecond(_mb);
    await tester.pump(const Duration(seconds: 2));
    final dot = nowDot(tester);
    expect(dot, isNotNull);
    expect(dot!.dy, lessThan(base - 10), reason: '只有一个样本时右端点应按这个样本的速度抬高');
    expect(dot.dx, 600 - SpeedHistory.waveTail);
    expect(_painted(tester).stroke!.getBounds().top, dot.dy);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('只有一个速度为 0 的样本：右端点在基线上', (tester) async {
    final tickSecond = await _start(tester);
    await tickSecond(0);
    final dot = nowDot(tester);
    expect(dot, Offset(600 - SpeedHistory.waveTail, base));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('第二个样本到了：右端点从第一个样本的高度接着走', (tester) async {
    final tickSecond = await _start(tester);
    await tickSecond(_mb);
    await tester.pump(const Duration(seconds: 2));
    final first = nowDot(tester)!;
    await tickSecond(_mb);
    await tester.pump(const Duration(seconds: 2));
    expect(nowDot(tester)!.dy, closeTo(first.dy, 0.01));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('第一个样本到了：右端点从基线平滑地升上去，不是跳上去', (tester) async {
    final tickSecond = await _start(tester);
    await tickSecond(_mb);
    expect(nowDot(tester)!.dy, closeTo(base, 0.01));
    await tester.pump(const Duration(milliseconds: 150));
    final mid = nowDot(tester)!.dy;
    await tester.pump(const Duration(milliseconds: 600));
    expect(mid, inExclusiveRange(nowDot(tester)!.dy, base));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('刚连上、样本还少：连上以前的那一段贴着基线，不画成慢慢涨上来的斜线', (tester) async {
    final tickSecond = await _start(tester);
    for (var n = 1; n <= 3; n++) {
      await tickSecond(_mb);
      await tester.pump(const Duration(seconds: 2));
      final line = _painted(tester).stroke!.computeMetrics().single;
      // 一秒占 582 / 59 ≈ 10 像素：从右端点往左数 n 秒以前都没有数据
      final before = 600 - SpeedHistory.waveTail - (n + 1) * 10;
      for (var d = 0.0; d < line.length; d += 4) {
        final at = line.getTangentForOffset(d)!.position;
        if (at.dx < before) expect(at.dy, closeTo(base, 0.01), reason: '$n 个样本，x = ${at.dx}');
      }
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('数据满一分钟：线从左边缘那一秒的高度开始，不从基线竖着画上去', (tester) async {
    final tickSecond = await _start(tester);
    for (var i = 0; i < SpeedSamples.capacity + 2; i++) {
      await tickSecond(_mb);
    }
    // 滑动中途和停下以后都看
    for (final wait in [const Duration(milliseconds: 400), const Duration(seconds: 2)]) {
      await tester.pump(wait);
      final bounds = _painted(tester).stroke!.getBounds();
      expect(bounds.left, 0);
      expect(bounds.bottom, lessThan(base - 10), reason: '速度一直没变：整条线是平的');
    }
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('有流量时：每一秒都匀速滑满，中途不停，连起来是连续的', (tester) async {
    final tickSecond = await _start(tester);
    for (var i = 0; i < 3; i++) {
      await tickSecond(_mb * (i + 1));
      await tester.pump(const Duration(milliseconds: 16));
      expect(await _moving(tester), isTrue, reason: '第 ${i + 1} 秒：在滑');
      await tester.pump(const Duration(milliseconds: 614));
      expect(await _moving(tester), isTrue, reason: '第 ${i + 1} 秒：0.8 秒时还在滑');
      await tester.pump(const Duration(milliseconds: 130));
    }
    await tester.pump(const Duration(seconds: 2));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('一直没有流量：线贴着基线不动，不为它出帧；有了流量才动', (tester) async {
    final tickSecond = await _start(tester);
    for (var i = 0; i < 3; i++) {
      await tickSecond(0);
      await tester.pump(const Duration(milliseconds: 16));
      expect(await _framePending(tester), isFalse, reason: '第 ${i + 1} 秒');
    }
    await tickSecond(_mb);
    await tester.pump(const Duration(milliseconds: 16));
    expect(await _moving(tester), isTrue);
    await tester.pump(const Duration(seconds: 2));
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('最后一个有流量的样本移出一分钟以后：量程回落也不为它出帧', (tester) async {
    final tickSecond = await _start(tester);
    await tickSecond(_mb);
    await tester.pump(const Duration(seconds: 2));
    for (var i = 0; i < SpeedSamples.capacity - 1; i++) {
      await tickSecond(0);
      await tester.pump(const Duration(seconds: 2));
    }
    // 再来一个 0：1 MB 那一秒移出窗口，一分钟里全是 0，量程从 1 MB 那一档回落
    await tickSecond(0);
    await tester.pump(const Duration(milliseconds: 16));
    expect(await _framePending(tester), isFalse, reason: '一分钟里都没有流量：量程回落那一下不出帧');
    debugDefaultTargetPlatformOverride = null;
  });
}
