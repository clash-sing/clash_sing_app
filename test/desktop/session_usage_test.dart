import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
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

ClientStatus _totals({required int down, required int up}) => ClientStatus(
  memory: 0,
  goroutines: 0,
  connectionsIn: 0,
  connectionsOut: 0,
  trafficAvailable: true,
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

  Future<_FakeVpnBloc> pump(WidgetTester tester, VpnState state) async {
    final vpn = _FakeVpnBloc();
    addTearDown(vpn.close);
    vpn.push(state);
    await tester.pumpWidget(
      BlocProvider<VpnBloc>.value(
        value: vpn,
        child: MaterialApp(
          theme: lightTheme,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: const Scaffold(body: SessionUsage()),
        ),
      ),
    );
    await tester.pump();
    return vpn;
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
    now = now.add(const Duration(minutes: 42));
    await tester.pumpWidget(const SizedBox());
    await pump(tester, VpnState(proxyState: const ProxyStarted(), clientStatus: _totals(down: 2048, up: 512)));
    expect(find.text('本次 42 分钟'), findsOneWidget);
  });

  testWidgets('没看到这一次连接的开始：整行不写（累计量也不是从连接开始算的）', (tester) async {
    await pump(tester, VpnState(proxyState: const ProxyStarted(), clientStatus: _totals(down: 2048, up: 512)));
    expect(find.textContaining('本次'), findsNothing);
  });
}
