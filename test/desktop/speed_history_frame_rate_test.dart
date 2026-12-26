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

/// 只有曲线，宽 600。[tickers] 为 false 时像被别的页面盖住（[TickerMode] 关着）。
Widget _app(VpnBloc vpn, ValueListenable<bool> tickers, double height) => BlocProvider<VpnBloc>.value(
  value: vpn,
  child: MaterialApp(
    theme: lightTheme,
    locale: const Locale('zh'),
    localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: S.supportedLocales,
    home: ValueListenableBuilder<bool>(
      valueListenable: tickers,
      builder: (context, on, child) => TickerMode(enabled: on, child: child!),
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 600,
            height: height,
            child: const SpeedHistory.wave(key: ValueKey('wave'), fill: Color(0xFFFFFFFF), line: Color(0xFF2F5BE0)),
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
  double height = 48,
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
  await tester.pumpWidget(_app(vpn, tickerMode ?? ValueNotifier(tickers), height));
  return (int down) async {
    final next = VpnState(proxyState: const ProxyStarted(), clientStatus: _status(down: down));
    LiveTraffic.track(state, next);
    vpn.push(next);
    state = next;
    // 状态经流送到部件：第一帧之后部件才收到，它要的那一次重建在第二帧
    await tester.pump();
    await tester.pump();
  };
}

/// 按 60 Hz 走 [seconds] 秒，数一数曲线为滑动要了几帧。
Future<int> _framesOver(WidgetTester tester, double seconds) async {
  var frames = 0;
  for (var i = 0; i < (seconds * 60).round(); i++) {
    await tester.binding.delayed(_vsync);
    if (!tester.binding.hasScheduledFrame) continue;
    frames++;
    await tester.pump();
  }
  return frames;
}

/// 线最右端（「此刻」）的高度，从上往下量。
double _head(WidgetTester tester) {
  final m = _stroke(tester).computeMetrics().single;
  return m.getTangentForOffset(m.length)!.position.dy;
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

/// 出帧的次数跟着线挪的距离走：每挪约一个像素一帧，看起来是连续的；挪得快时最多每秒 30 帧。
void main() {
  testWidgets('网速平稳：一秒只横着挪十个像素，画十来帧，不是 30 帧', (tester) async {
    final tick = await _start(tester);
    for (var i = 0; i < 12; i++) {
      await tick(_mb);
      await _framesOver(tester, 1);
    }
    await tick(_mb);
    expect(await _framesOver(tester, 1), inInclusiveRange(9, 13));
  });

  testWidgets('网速大起大落：「此刻」要走大半个图高，帧数自己加上去，每一帧挪得不多，不一跳一跳', (tester) async {
    const height = 120.0;
    final tick = await _start(tester, height: height);
    for (final v in [8 * _mb, 8 * _mb, 8 * _mb]) {
      await tick(v);
      await _framesOver(tester, 1);
    }
    await tick(0);
    await tester.pump();
    var frames = 0;
    var biggest = 0.0;
    final from = _head(tester);
    var last = from;
    for (var i = 0; i < 60; i++) {
      await tester.binding.delayed(_vsync);
      if (!tester.binding.hasScheduledFrame) continue;
      frames++;
      await tester.pump();
      final now = _head(tester);
      if ((now - last).abs() > biggest) biggest = (now - last).abs();
      last = now;
    }
    expect((last - from).abs(), greaterThan(height * 0.4), reason: '这一秒真的走了很远');
    expect(frames, inInclusiveRange(24, 31));
    expect(biggest, lessThan(height * 0.05));
  });

  testWidgets('只有零星的后台流量（每秒不到 10 KB）：线是贴着底的平线，不为它出帧', (tester) async {
    final tick = await _start(tester);
    for (final v in [0, 300, 0, 9 * 1024, 4096]) {
      await tick(v);
      expect(await _framesOver(tester, 1), 0, reason: '$v 字节');
      expect(_stroke(tester).getBounds().height, 0, reason: '$v 字节');
    }
  });

  testWidgets('网速刚过 10 KB：线从底下慢慢起来，前面那些更小的数不会一起冒出来', (tester) async {
    final tick = await _start(tester);
    for (var i = 0; i < 5; i++) {
      await tick(9 * 1024);
      await _framesOver(tester, 1);
    }
    await tick(11 * 1024);
    await _framesOver(tester, 1);
    final bounds = _stroke(tester).getBounds();
    expect(bounds.height, greaterThan(0));
    expect(bounds.height, lessThan(48 * 0.2));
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
    // 不画帧、越过一个出帧间隔：定时器到期也不该再排帧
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
