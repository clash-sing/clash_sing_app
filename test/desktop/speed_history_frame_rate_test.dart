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

ClientStatus _status({required int down}) => ClientStatus(
  memory: 0,
  goroutines: 0,
  connectionsIn: 0,
  connectionsOut: 0,
  trafficAvailable: true,
  uplink: 2048,
  downlink: down,
  uplinkTotal: 0,
  downlinkTotal: 0,
);

const _mb = 1048576;

/// 一帧的间隔：60 Hz 的屏幕。
const _vsync = Duration(microseconds: 16667);

/// 只有曲线，宽 600、高 48。[tickers] 为 false 时像被别的页面盖住（[TickerMode] 关着）。
Widget _app(VpnBloc vpn, ValueListenable<bool> tickers) => BlocProvider<VpnBloc>.value(
  value: vpn,
  child: MaterialApp(
    theme: lightTheme,
    locale: const Locale('zh'),
    localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: S.supportedLocales,
    home: ValueListenableBuilder<bool>(
      valueListenable: tickers,
      builder: (context, on, child) => TickerMode(enabled: on, child: child!),
      child: const Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 600,
            height: 48,
            child: SpeedHistory.wave(key: ValueKey('wave'), fill: Color(0xFFFFFFFF), line: Color(0xFF2F5BE0)),
          ),
        ),
      ),
    ),
  ),
);

/// 建好界面，返回一个「来一秒新数」的函数。[tickerMode] 给了时由它开关 [TickerMode]。
Future<Future<void> Function(int down)> _start(
  WidgetTester tester, {
  bool tickers = true,
  ValueListenable<bool>? tickerMode,
}) async {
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
  var state = VpnState(proxyState: const ProxyStarted(), clientStatus: _status(down: 0));
  vpn.push(state);
  await tester.pumpWidget(_app(vpn, tickerMode ?? ValueNotifier(tickers)));
  return (int down) async {
    final next = VpnState(proxyState: const ProxyStarted(), clientStatus: _status(down: down));
    LiveTraffic.track(state, next);
    vpn.push(next);
    state = next;
    await tester.pump();
  };
}

/// 按 60 Hz 走 [seconds] 秒，数一数曲线换了几次样子（每换一次就是为它画了一帧）。
Future<int> _framesOver(WidgetTester tester, double seconds) async {
  var frames = 0;
  var last = _stroke(tester).getBounds();
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.pump(_vsync);
    final now = _stroke(tester).getBounds();
    if (now != last) frames++;
    last = now;
  }
  return frames;
}

/// 曲线这一帧描的那条线。
Path _stroke(WidgetTester tester) {
  late Path stroke;
  expect(
    tester.renderObject(find.descendant(of: find.byKey(const ValueKey('wave')), matching: find.byType(CustomPaint))),
    paints..everything((Symbol method, List<dynamic> args) {
      if (method == #drawPath && (args[1] as Paint).style == PaintingStyle.stroke) stroke = args[0] as Path;
      return true;
    }),
  );
  return stroke;
}

/// 曲线每秒滑一格，一帧挪不到一个像素：每秒 30 帧左右就是连续的，不按屏幕刷新率出帧。
void main() {
  testWidgets('有流量时：曲线每秒换样子不超过 31 次，也不少于 24 次', (tester) async {
    final tick = await _start(tester);
    await tick(_mb);
    await tester.pump(const Duration(seconds: 1));
    await tick(2 * _mb);
    final frames = await _framesOver(tester, 1);
    expect(frames, inInclusiveRange(24, 31));
  });

  testWidgets('限了帧率仍在连续地滑：相隔三分之一秒的两帧，线的位置不一样', (tester) async {
    final tick = await _start(tester);
    await tick(_mb);
    await tester.pump(const Duration(seconds: 1));
    await tick(2 * _mb);
    await tester.pump(const Duration(milliseconds: 300));
    final a = _stroke(tester).getBounds();
    await tester.pump(const Duration(milliseconds: 333));
    final b = _stroke(tester).getBounds();
    expect(a, isNot(b));
  });

  testWidgets('被别的页面盖住（TickerMode 关着）：来了新数不跟着滑', (tester) async {
    final tick = await _start(tester, tickers: false);
    await tick(_mb);
    await tester.pump(const Duration(seconds: 1));
    await tick(2 * _mb);
    expect(await _framesOver(tester, 1), 0);
  });

  testWidgets('滑到一半被盖住：不再要帧，线停在原处；露出来以后接着滑', (tester) async {
    final tickers = ValueNotifier(true);
    addTearDown(tickers.dispose);
    final tick = await _start(tester, tickerMode: tickers);
    await tick(_mb);
    await tester.pump(const Duration(seconds: 1));
    await tick(2 * _mb);
    // 第一帧记下滑动的起点，这时线还没动
    await tester.pump();
    final start = _stroke(tester).getBounds();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_stroke(tester).getBounds(), isNot(start), reason: '盖住之前线没有在滑');
    tickers.value = false;
    await tester.pump();
    final covered = _stroke(tester).getBounds();
    // 不画帧、越过几个出帧间隔（25 毫秒）：定时器到期也不该再排帧
    await tester.binding.delayed(const Duration(milliseconds: 150));
    expect(tester.binding.hasScheduledFrame, isFalse, reason: '盖住以后不再要帧');
    await tester.pump();
    expect(_stroke(tester).getBounds(), covered, reason: '盖住以后线停在原处');
    // 这一秒还没滑完：露出来以后按现在的时间接着滑
    tickers.value = true;
    await tester.pump();
    expect(await _framesOver(tester, 0.2), greaterThan(0), reason: '露出来以后接着滑');
  });
}
