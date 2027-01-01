import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc_provider.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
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

/// 只有曲线。[tickers] 为 false 时像被别的页面盖住（[TickerMode] 关着）。
Widget _app(VpnBloc vpn, ValueListenable<bool> tickers, double height, double width) => VpnBlocProvider.value(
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
            width: width,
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
  double width = 600,
  _FakeVpnBloc? vpn,
}) async {
  vpn ??= _FakeVpnBloc();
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
  await tester.pumpWidget(_app(vpn, tickerMode ?? ValueNotifier(tickers), height, width));
  return (int down) async {
    final next = VpnState(proxyState: const ProxyStarted(), clientStatus: _status(down: down));
    LiveTraffic.track(state, next);
    vpn!.push(next);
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

/// 走完这一秒，[each] 在画出的每一帧之后看一眼。
Future<int> _eachFrame(WidgetTester tester, void Function() each) async {
  var frames = 0;
  for (var i = 0; i < 60; i++) {
    await tester.binding.delayed(_vsync);
    if (!tester.binding.hasScheduledFrame) continue;
    frames++;
    await tester.pump();
    each();
  }
  return frames;
}

/// 线在 [x] 处的高度，从上往下量。
double _heightAt(WidgetTester tester, double x) {
  final m = _stroke(tester).computeMetrics().single;
  var lo = 0.0;
  var hi = m.length;
  // 线从左往右走，不回头：二分找到 x
  for (var i = 0; i < 40; i++) {
    final mid = (lo + hi) / 2;
    if (m.getTangentForOffset(mid)!.position.dx < x) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  return m.getTangentForOffset(hi)!.position.dy;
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

/// 出帧的次数跟着线挪的距离走：竖着每挪约两个像素、横着约三个像素一帧，看起来是连续的；挪得快时最多每秒 30 帧。
/// Windows 上一帧要重画整个窗口：帧数就是开销。
void main() {
  testWidgets('网速平稳：一秒只横着挪十个像素，画 10 帧，间隔一样长', (tester) async {
    final tick = await _start(tester);
    for (var i = 0; i < 12; i++) {
      await tick(_mb);
      await _framesOver(tester, 1);
    }
    await tick(_mb);
    await tester.pump();
    final gaps = <int>{};
    var since = 0;
    var frames = 0;
    for (var i = 0; i < 60; i++) {
      since++;
      await tester.binding.delayed(_vsync);
      if (!tester.binding.hasScheduledFrame) continue;
      await tester.pump();
      frames++;
      gaps.add(since);
      since = 0;
    }
    expect(frames, 10);
    expect(gaps, {6}, reason: '每 6 次刷新一帧，不忽长忽短');
  });

  testWidgets('窗口最大化、网速平稳：一秒横着挪二十多个像素，仍是 10 帧', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1646, 1000);
    addTearDown(tester.view.reset);
    final tick = await _start(tester, width: 1414);
    expect(tester.getSize(find.byKey(const ValueKey('wave'))).width, 1414);
    for (var i = 0; i < 12; i++) {
      await tick(_mb);
      await _framesOver(tester, 1);
    }
    await tick(_mb);
    expect(await _framesOver(tester, 1), 10);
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
    expect(frames, inInclusiveRange(20, 31));
    expect(biggest, lessThan(height * 0.05));
  });

  testWidgets('网速中等起伏：「此刻」走二三十个像素，每一帧最多挪三四个像素', (tester) async {
    final tick = await _start(tester, height: 120);
    for (var i = 0; i < 12; i++) {
      await tick(4 * _mb);
      await _framesOver(tester, 1);
    }
    await tick(2 * _mb);
    await tester.pump();
    final from = _head(tester);
    var last = from;
    var biggest = 0.0;
    await _eachFrame(tester, () {
      final now = _head(tester);
      biggest = math.max(biggest, (now - last).abs());
      last = now;
    });
    expect((last - from).abs(), inInclusiveRange(20, 35), reason: '这一秒走了二三十个像素');
    expect(biggest, lessThan(4.2));
  });

  testWidgets('小流量时突然大下载：量程一下大几百倍，线也是慢慢换过去，不先塌到底再升起来', (tester) async {
    const height = 120.0;
    final tick = await _start(tester, height: height);
    for (var i = 0; i < 12; i++) {
      await tick(60 * 1024);
      await _framesOver(tester, 1);
    }
    await tick(12 * _mb);
    await tester.pump();
    var head = _head(tester);
    var middle = _heightAt(tester, 540);
    var biggest = 0.0;
    await _eachFrame(tester, () {
      final (h, m) = (_head(tester), _heightAt(tester, 540));
      biggest = [biggest, (h - head).abs(), (m - middle).abs()].reduce(math.max);
      (head, middle) = (h, m);
    });
    expect(middle, greaterThan(height * 0.9), reason: '以前的小流量在新的量程里几乎贴着底');
    expect(biggest, lessThan(height * 0.06));
  });

  testWidgets('数据满一分钟：最旧的一秒从左边滑出去，换到下一秒时整条线都接得上', (tester) async {
    const width = 740.0;
    final tick = await _start(tester, height: 120, width: width);
    // 起伏的流量：最旧的那一秒每次都不一样
    int at(int i) => (3 + 2 * math.sin(i * 1.3)) * _mb ~/ 1;
    const xs = [0.5, 3.0, 8.0, 14.0, 30.0, 200.0, 700.0];
    for (var i = 0; i < 70; i++) {
      final before = [if (i > 0) for (final x in xs) _heightAt(tester, x)];
      await tick(at(i));
      if (i > 0) {
        for (final (j, x) in xs.indexed) {
          expect(_heightAt(tester, x), closeTo(before[j], 0.1), reason: '第 $i 秒，x = $x');
        }
      }
      await _framesOver(tester, 1);
      await tester.pump(_vsync);
    }
  });

  testWidgets('下载停了一分钟：剩下的那点尾巴原样从左边滑出去，不会因为量程变小又高起来', (tester) async {
    const height = 120.0;
    final tick = await _start(tester, height: height);
    for (var i = 0; i < 3; i++) {
      await tick(8 * _mb);
      await _framesOver(tester, 1);
    }
    for (var i = 0; i < SpeedSamples.capacity - 2; i++) {
      await tick(0);
      await _framesOver(tester, 1);
    }
    var lowest = 0.0;
    var frames = 0;
    for (var i = 0; i < 12; i++) {
      await tick(0);
      frames = await _eachFrame(tester, () {
        final now = _heightAt(tester, 1);
        expect(now, greaterThan(lowest - 0.5), reason: '第 $i 秒');
        lowest = math.max(lowest, now);
      });
    }
    expect(_stroke(tester).getBounds().height, lessThan(0.6), reason: '尾巴滑完了，看上去是一条平线');
    expect(frames, 0, reason: '看不出在动就不出帧');
  });

  testWidgets('大下载停了一分钟、还有小流量：量程等尾巴滑完才变小，尾巴不会一次次又高起来', (tester) async {
    const height = 120.0;
    final tick = await _start(tester, height: height);
    for (var i = 0; i < 3; i++) {
      await tick(8 * _mb);
      await _framesOver(tester, 1);
    }
    for (var i = 0; i < SpeedSamples.capacity - 2; i++) {
      await tick(20 * 1024);
      await _framesOver(tester, 1);
    }
    var lowest = 0.0;
    for (var i = 0; i < 8; i++) {
      await tick(20 * 1024);
      await _eachFrame(tester, () {
        final now = _heightAt(tester, 1);
        expect(now, greaterThan(lowest - 0.5), reason: '第 $i 秒');
        lowest = math.max(lowest, now);
      });
    }
    // 尾巴走完，量程换到小流量那一档：线又看得出高低
    for (var i = 0; i < 12; i++) {
      await tick(20 * 1024);
      await _framesOver(tester, 1);
    }
    expect(_head(tester), lessThan(height * 0.6));
  });

  testWidgets('断开再连上：上一次连接的曲线不留下来', (tester) async {
    final vpn = _FakeVpnBloc();
    final tick = await _start(tester, vpn: vpn);
    for (var i = 0; i < 5; i++) {
      await tick(8 * _mb);
      await _framesOver(tester, 1);
    }
    expect(_stroke(tester).getBounds().height, greaterThan(10));
    vpn.push(const VpnState(proxyState: ProxyStopped()));
    await tester.pump();
    await tester.pump();
    await tick(0);
    expect(_stroke(tester).getBounds().height, 0);
    expect(await _framesOver(tester, 1), 0);
  });

  testWidgets('持续大下载：换到下一秒时，「此刻」左边那一小段线不换弯法', (tester) async {
    const xs = [566.0, 570.0, 574.0, 577.0];
    final tick = await _start(tester, height: 80);
    for (var i = 0; i < 6; i++) {
      await tick(0);
      await _framesOver(tester, 1);
    }
    for (var i = 0; i < 4; i++) {
      final before = [for (final x in xs) _heightAt(tester, x)];
      await tick(8 * _mb);
      for (final (j, x) in xs.indexed) {
        expect(_heightAt(tester, x), closeTo(before[j], 0.6), reason: '第 $i 秒，x = $x');
      }
      await _framesOver(tester, 1);
      await tester.pump(_vsync);
    }
  });

  testWidgets('一连上就有流量：第二秒的数到了，已经画出来的那一小段线不换弯法', (tester) async {
    const xs = [566.0, 570.0, 574.0, 577.0];
    final tick = await _start(tester, height: 80);
    await tick(_mb);
    await _framesOver(tester, 1);
    await tester.pump(_vsync);
    final before = [for (final x in xs) _heightAt(tester, x)];
    await tick(_mb);
    for (final (j, x) in xs.indexed) {
      expect(_heightAt(tester, x), closeTo(before[j], 0.6), reason: 'x = $x');
    }
  });

  testWidgets('先陡升、再缓缓升到顶：肩是圆的，不是斜切的一刀', (tester) async {
    const width = 740.0;
    final tick = await _start(tester, height: 80, width: width);
    for (final kb in [10, 0, 0, 3000, 2200, 400, 80]) {
      await tick(kb * 1024);
      await _framesOver(tester, 1);
    }
    await tester.pump(const Duration(seconds: 1));
    const step = (width - SpeedHistory.waveTail) / (SpeedSamples.capacity - 1);
    // 肩在 3000 那一秒，顶在 2200 那一秒：3 秒前和 2 秒前的点
    const shoulder = width - SpeedHistory.waveTail - 3 * step;
    final chord = (_heightAt(tester, shoulder) + _heightAt(tester, shoulder + step)) / 2;
    final bulge = chord - _heightAt(tester, shoulder + step / 2);
    expect(bulge, greaterThan(3), reason: '两点中间鼓到连线上面多少像素：贴着连线就是斜切的一刀');
  });

  testWidgets('陡升以后几乎走平：线不冲过最高的那一秒再落回来', (tester) async {
    const width = 740.0;
    final tick = await _start(tester, height: 80, width: width);
    for (final kb in [10, 0, 0, 3000, 1750, 400, 80]) {
      await tick(kb * 1024);
      await _framesOver(tester, 1);
    }
    await tester.pump(const Duration(seconds: 1));
    const step = (width - SpeedHistory.waveTail) / (SpeedSamples.capacity - 1);
    // 最高的是 1750 那一秒（平滑以后比 3000 那一秒还高一点）：2 秒前的点
    final peak = _heightAt(tester, width - SpeedHistory.waveTail - 2 * step);
    expect(_stroke(tester).getBounds().top, closeTo(peak, 0.1));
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

  testWidgets('上一秒没滑完就来了新的一秒：换量程换到一半，线从画着的高度接着走', (tester) async {
    const width = 600.0;
    const head = width - SpeedHistory.waveTail;
    final tick = await _start(tester, height: 80, width: width);
    for (var i = 0; i < 12; i++) {
      await tick(60 * 1024);
      await _framesOver(tester, 1);
    }
    await tick(12 * _mb);
    final start = _heightAt(tester, 540);
    await tester.pump(const Duration(milliseconds: 500));
    final (history, now) = (_heightAt(tester, 540), _heightAt(tester, head));
    expect(history, greaterThan(start + 5), reason: '量程正换到一半');
    await tick(12 * _mb);
    expect(_heightAt(tester, 540), closeTo(history, 0.1), reason: '以前的点从画着的高度接着走');
    expect(_heightAt(tester, head), closeTo(now, 0.1), reason: '「此刻」从画着的高度接着走');
    await _framesOver(tester, 1);
    await tester.pump(_vsync);
    expect(_heightAt(tester, 540), greaterThan(80 * 0.9), reason: '滑完时以前的小流量贴着底');
  });

  testWidgets('上一秒没滑完就来了新的一秒：数据满一分钟，正从左边滑出去的点也从画着的高度接着走', (tester) async {
    const width = 600.0;
    const head = width - SpeedHistory.waveTail;
    const step = head / (SpeedSamples.capacity - 1);
    final tick = await _start(tester, height: 120, width: width);
    // 起伏的流量：每个点的高度都不一样
    for (var i = 0; i < 65; i++) {
      await tick((3 + 2 * math.sin(i * 1.3)) * _mb ~/ 1);
      await _framesOver(tester, 1);
    }
    await tick(40 * _mb);
    await tester.pump(const Duration(milliseconds: 500));
    // 滑到一半：几秒前的点在它该到的地方右边半格。60 秒前的已经在左边缘以外，59 秒前的正往外走
    const agos = [1, 2, 3, 10, 30, 58, 59, 60];
    final before = [for (final ago in agos) _heightAt(tester, head - (ago - 0.5) * step)];
    final now = _heightAt(tester, head);
    await tick(40 * _mb);
    for (final (j, ago) in agos.indexed) {
      expect(_heightAt(tester, head - ago * step), closeTo(before[j], 0.1), reason: '画着的高度接不上：$ago 秒前的点');
    }
    expect(_heightAt(tester, head), closeTo(now, 0.1), reason: '画着的高度接不上：「此刻」');
  });

  testWidgets('滑到一半被盖住，盖着时又来了几秒：露出来时每个点在自己的高度上，不堆在盖住那一刻的高度', (tester) async {
    const width = 600.0;
    const height = 80.0;
    const head = width - SpeedHistory.waveTail;
    const step = head / (SpeedSamples.capacity - 1);
    final tickers = ValueNotifier(true);
    addTearDown(tickers.dispose);
    final tick = await _start(tester, tickerMode: tickers, height: height, width: width);
    for (var i = 0; i < 12; i++) {
      await tick(60 * 1024);
      await _framesOver(tester, 1);
    }
    await tick(12 * _mb);
    await tester.pump(const Duration(milliseconds: 300));
    tickers.value = false;
    await tester.pump();
    // 盖着的时候来的几秒：大小不一样，量程都是 20 MB
    for (final v in [30 * _mb, 6 * _mb, 20 * _mb]) {
      await tick(v);
      expect(await _framesOver(tester, 1), 0);
    }
    tickers.value = true;
    await tester.pump();
    // 画的数减掉 10 KB 再平滑（见 smoothSpeed）；图上下各留一点边
    double? last = 50.0 * 1024;
    final smooth = [for (final v in [12, 30, 6, 20]) last = smoothSpeed(last, v * _mb - 10 * 1024)];
    double y(double v) => (height - 1.5) - v / (20 * _mb) * (height - 1.5 - 8);
    // 最新的一秒刚要滑进来：它前面的一秒还在最右边，再往前的各差一格
    expect(_heightAt(tester, head), closeTo(y(smooth[2]), 0.3), reason: '1 秒前');
    expect(_heightAt(tester, head - step), closeTo(y(smooth[1]), 0.3), reason: '2 秒前');
    expect(_heightAt(tester, head - 2 * step), closeTo(y(smooth[0]), 0.3), reason: '3 秒前');
    expect(_heightAt(tester, 400), closeTo(height - 1.5, 0.3), reason: '以前的小流量贴着底');
  });

  testWidgets('换量程的那一秒：帧数按线真正挪的最远距离算，「此刻」几乎不动、历史点挪近四十个像素，就画二十帧左右', (tester) async {
    final tick = await _start(tester, height: 160);
    for (var i = 0; i < 12; i++) {
      await tick(61 * 1024);
      await _framesOver(tester, 1);
    }
    final from = _heightAt(tester, 540);
    await tick(152 * 1024);
    final frames = await _framesOver(tester, 1);
    expect(_heightAt(tester, 540) - from, inInclusiveRange(36, 41), reason: '历史点挪了近四十个像素');
    expect(frames, inInclusiveRange(18, 23), reason: '帧数和线真正挪的距离对不上：只看「此刻」的话是 10 帧');
  });
}
