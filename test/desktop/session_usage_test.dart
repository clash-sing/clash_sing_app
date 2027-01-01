import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc_provider.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/noop_flutter_sing_box.dart';

class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc() : super(singBox: NoopFlutterSingBox());

  // ignore: invalid_use_of_visible_for_testing_member
  void push(VpnState s) => emit(s);
}

ClientStatus _totals({required int down, required int up, bool trafficAvailable = true}) => ClientStatus(
  memory: 0,
  goroutines: 0,
  connectionsIn: 0,
  connectionsOut: 0,
  trafficAvailable: trafficAvailable,
  uplink: 0,
  downlink: 0,
  uplinkTotal: up,
  downlinkTotal: down,
);

/// 主页上「本次」那一行：这一次连接连了多久、用了多少流量。
void main() {
  var now = DateTime(2030, 1, 1, 12);
  setUp(() {
    now = DateTime(2030, 1, 1, 12);
    LiveTraffic.clock = () => now;
    LiveTraffic.since.value = null;
  });
  tearDown(() {
    LiveTraffic.clock = DateTime.now;
    LiveTraffic.since.value = null;
  });

  const stopped = VpnState(proxyState: ProxyStopped());
  const starting = VpnState(proxyState: ProxyStarting());
  const started = VpnState(proxyState: ProxyStarted());

  test('看到连接中变成已连接：记下这一刻；断开以后清掉', () {
    LiveTraffic.track(stopped, starting);
    expect(LiveTraffic.since.value, isNull);
    LiveTraffic.track(starting, started);
    expect(LiveTraffic.since.value, now);
    // 连着的时候状态一直在来：开始的时刻不变
    final first = now;
    now = now.add(const Duration(minutes: 5));
    LiveTraffic.track(started, started);
    expect(LiveTraffic.since.value, first);
    LiveTraffic.track(started, const VpnState(proxyState: ProxyStopping()));
    expect(LiveTraffic.since.value, isNull);
  });

  test('App 打开时内核已经连着（没看到连接中）：不知道从什么时候开始，不记', () {
    LiveTraffic.track(stopped, started);
    expect(LiveTraffic.since.value, isNull);
  });

  Future<_FakeVpnBloc> pump(
    WidgetTester tester,
    VpnState state, {
    Locale locale = const Locale('zh'),
    double textScale = 1,
    double? width,
  }) async {
    final vpn = _FakeVpnBloc();
    addTearDown(vpn.close);
    vpn.push(state);
    await tester.pumpWidget(
      VpnBlocProvider.value(
        value: vpn,
        child: MaterialApp(
          theme: lightTheme,
          locale: locale,
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: width == null
                ? const SessionUsage()
                // 和主页一样：右栏里靠右下对齐
                : Align(
                    alignment: Alignment.topRight,
                    child: SizedBox(
                      width: width,
                      child: const Align(alignment: AlignmentDirectional.bottomEnd, child: SessionUsage()),
                    ),
                  ),
          ),
        ),
      ),
    );
    await tester.pump();
    return vpn;
  }

  // 状态先报给 LiveTraffic（App 里常驻的绑定先于界面收到同一次变化），再推给界面
  Future<VpnState> next(WidgetTester tester, _FakeVpnBloc vpn, VpnState previous, VpnState current) async {
    LiveTraffic.track(previous, current);
    vpn.push(current);
    // bloc 的变化是异步送到的：多推一帧再看
    await tester.pump();
    await tester.pump();
    return current;
  }

  testWidgets('看到了这一次连接的开始：写连了多久和这一次下载、上传的总量', (tester) async {
    LiveTraffic.track(starting, started);
    now = now.add(const Duration(hours: 1, minutes: 5));
    await pump(tester, VpnState(proxyState: const ProxyStarted(), clientStatus: _totals(down: 1610612736, up: 83886080)));
    expect(find.text('本次 1 小时 5 分钟'), findsOneWidget);
    // 流量另起一行，窄的窗口也写得全
    expect(find.text('↓ 1.5 GB  ↑ 80.0 MB'), findsOneWidget);
    expect(tester.getRect(find.text('↓ 1.5 GB  ↑ 80.0 MB')).top, greaterThanOrEqualTo(tester.getRect(find.text('本次 1 小时 5 分钟')).bottom));
  });

  testWidgets('不到一小时只写分钟；不到一分钟写「不到 1 分钟」', (tester) async {
    LiveTraffic.track(starting, started);
    now = now.add(const Duration(seconds: 20));
    await pump(tester, VpnState(proxyState: const ProxyStarted(), clientStatus: _totals(down: 2048, up: 512)));
    expect(find.text('本次 不到 1 分钟'), findsOneWidget);
    expect(find.text('↓ 2.0 KB  ↑ 512 B'), findsOneWidget);
  });

  testWidgets('已经显示着的「本次」：每来一条新状态，时长和流量跟着刷新', (tester) async {
    LiveTraffic.track(starting, started);
    now = now.add(const Duration(seconds: 20));
    var state = VpnState(proxyState: const ProxyStarted(), clientStatus: _totals(down: 2048, up: 512));
    final vpn = await pump(tester, state);
    expect(find.text('本次 不到 1 分钟'), findsOneWidget);
    expect(find.text('↓ 2.0 KB  ↑ 512 B'), findsOneWidget);
    now = now.add(const Duration(minutes: 42));
    state = await next(
      tester,
      vpn,
      state,
      VpnState(proxyState: const ProxyStarted(), clientStatus: _totals(down: 4096, up: 1024)),
    );
    expect(find.text('本次 42 分钟'), findsOneWidget, reason: '时长跟着新状态刷新');
    expect(find.text('↓ 4.0 KB  ↑ 1.0 KB'), findsOneWidget, reason: '流量跟着新状态刷新');
  });

  testWidgets('重新连接：这一次的状态来之前不写上一次连接的累计量，来了以后写这一次的', (tester) async {
    // 只有鼠标操作的平台上记「本次」（常驻的绑定只在那里）
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    LiveTraffic.fresh.value = false;
    addTearDown(() => LiveTraffic.fresh.value = false);
    final old = _totals(down: 1610612736, up: 83886080);
    LiveTraffic.track(starting, started);
    var state = const VpnState(proxyState: ProxyStarted());
    final vpn = await pump(tester, state);
    state = await next(tester, vpn, state, VpnState(proxyState: const ProxyStarted(), clientStatus: old));
    expect(find.text('↓ 1.5 GB  ↑ 80.0 MB'), findsOneWidget);
    // 断开、连接中、再连上：连接状态里还留着上一次连接最后那一条
    state = await next(tester, vpn, state, VpnState(proxyState: const ProxyStopped(), clientStatus: old));
    expect(find.textContaining('本次'), findsNothing);
    state = await next(tester, vpn, state, VpnState(proxyState: const ProxyStarting(), clientStatus: old));
    now = now.add(const Duration(seconds: 2));
    state = await next(tester, vpn, state, VpnState(proxyState: const ProxyStarted(), clientStatus: old));
    expect(find.text('本次 不到 1 分钟'), findsOneWidget);
    expect(find.text('↓ 1.5 GB  ↑ 80.0 MB'), findsNothing, reason: '这一次的状态还没来，不写上一次连接的累计量');
    expect(find.text('↓ --  ↑ --'), findsOneWidget);
    // 这一次连接自己的第一条状态来了
    state = await next(
      tester,
      vpn,
      state,
      VpnState(proxyState: const ProxyStarted(), clientStatus: _totals(down: 3072, up: 1024)),
    );
    expect(find.text('↓ 3.0 KB  ↑ 1.0 KB'), findsOneWidget, reason: '这一次的状态来了，写这一次的累计量');
    // 内核不报流量：报来的累计量不可信，也不写
    state = await next(
      tester,
      vpn,
      state,
      VpnState(proxyState: const ProxyStarted(), clientStatus: _totals(down: 5120, up: 2048, trafficAvailable: false)),
    );
    expect(find.text('↓ 5.0 KB  ↑ 2.0 KB'), findsNothing, reason: '内核不报流量时不写累计量');
    expect(find.text('↓ --  ↑ --'), findsOneWidget);
  });

  testWidgets('窄的右栏、英文、文字放大：两行整个缩小，不截断', (tester) async {
    LiveTraffic.track(starting, started);
    now = now.add(const Duration(hours: 12, minutes: 34));
    await pump(
      tester,
      VpnState(proxyState: const ProxyStarted(), clientStatus: _totals(down: 314572800, up: 157286400)),
      locale: const Locale('en'),
      textScale: 1.43,
      width: 150,
    );
    for (final text in ['This session 12 h 34 min', '↓ 300.0 MB  ↑ 150.0 MB']) {
      final finder = find.text(text);
      expect(finder, findsOneWidget);
      final paragraph = tester.renderObject<RenderParagraph>(finder);
      // 排出来的宽度够写下整行，才没有被裁掉
      expect(
        paragraph.size.width,
        greaterThanOrEqualTo(paragraph.getMaxIntrinsicWidth(double.infinity) - 0.5),
        reason: '「$text」被裁掉了一截',
      );
      expect(tester.getRect(finder).width, lessThanOrEqualTo(150.5), reason: '「$text」画出盒子');
    }
  });

  testWidgets('没看到这一次连接的开始：整行不写（累计量也不是从连接开始算的）', (tester) async {
    await pump(tester, VpnState(proxyState: const ProxyStarted(), clientStatus: _totals(down: 2048, up: 512)));
    expect(find.textContaining('本次'), findsNothing);
  });
}
