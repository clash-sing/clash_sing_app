import 'dart:async';

import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_rig.dart';

/// 手机、平板：点了电源键、连接前的检查（等订阅更新最多八秒）还在走的这一段，已经算连接中。
void main() {
  setUp(SettingsStorage.mockInit);
  tearDown(() => freshGate = ensureSubscriptionFresh);

  ConnectionPhase phase(WidgetTester tester) => tester.widget<PowerButton>(find.byType(PowerButton)).phase;

  for (final (name, width) in [('手机', 400.0), ('平板', 1100.0)]) {
    testWidgets('$name：点了电源键马上是连接中；双击的第二下不算取消，只发一次启动请求', (tester) async {
      final gate = Completer<void>();
      var checks = 0;
      freshGate = () {
        checks++;
        return gate.future;
      };
      final rig = ShellRig();
      addTearDown(rig.dispose);
      await rig.pump(tester, width: width);
      expect(phase(tester), ConnectionPhase.idle);

      await tester.tap(find.byType(PowerButton));
      await tester.pump();
      await tester.pump();
      expect(phase(tester), ConnectionPhase.connecting);

      await tester.tap(find.byType(PowerButton));
      await tester.pump();
      await tester.pump();
      expect(checks, 1);

      gate.complete();
      await tester.pump();
      await tester.pump();
      expect(rig.vpn.events.whereType<VpnStartRequested>(), hasLength(1));
      // 内核一直没有反应（例如系统的授权框没有点）：不会一直停在连接中，还能再点
      await tester.pump(const Duration(seconds: 10));
      expect(phase(tester), ConnectionPhase.connecting, reason: '授权框还开着');
      await tester.pump(const Duration(seconds: 6));
      await tester.pump(const Duration(seconds: 1));
      expect(phase(tester), ConnectionPhase.idle);
      await tester.tap(find.byType(PowerButton));
      await tester.pump();
      expect(checks, 2);
      rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
      await tester.pump();
      rig.vpn.push(const VpnState());
      await tester.pump(const Duration(seconds: 2));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  }

  testWidgets('上一次连接失败以后再点：检查还在走时不再写失败', (tester) async {
    final gate = Completer<void>();
    freshGate = () => gate.future;
    final rig = ShellRig();
    addTearDown(rig.dispose);
    rig.vpn.push(const VpnState(failure: VpnErrorKind.other));
    await rig.pump(tester, width: 400);
    expect(phase(tester), ConnectionPhase.failed);
    await tester.tap(find.byType(PowerButton));
    await tester.pump();
    await tester.pump();
    expect(phase(tester), ConnectionPhase.connecting);
    gate.complete();
    await tester.pump();
    await tester.pump();
    // 又失败一次：等的那一段收掉，写回失败
    rig.vpn.push(const VpnState(failure: VpnErrorKind.other, error: 'x', errorIsFailure: true));
    await tester.pump();
    await tester.pump();
    expect(phase(tester), ConnectionPhase.failed);
    await tester.pump(const Duration(seconds: 3));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  group('连接中再点电源键是取消', () {
    late DateTime now;
    setUp(() {
      now = DateTime(2000);
      connectClock = () => now;
    });
    tearDown(() => connectClock = DateTime.now);

    for (final (name, width, height) in [('手机', 400.0, 700.0), ('平板', 1100.0, 700.0), ('横放的手机', 1000.0, 380.0)]) {
      testWidgets('$name：连接前的检查还在走时取消，回到未连接，检查走完也不发启动请求', (tester) async {
        final gate = Completer<void>();
        freshGate = () => gate.future;
        final rig = ShellRig();
        addTearDown(rig.dispose);
        await rig.pump(tester, width: width, height: height);
        await tester.tap(find.byType(PowerButton));
        await tester.pump();
        await tester.pump();
        expect(phase(tester), ConnectionPhase.connecting);

        now = now.add(const Duration(seconds: 1));
        await tester.tap(find.byType(PowerButton));
        await tester.pump();
        expect(phase(tester), ConnectionPhase.idle);
        gate.complete();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
        expect(rig.vpn.events.whereType<VpnStopRequested>(), isEmpty);
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));

      testWidgets('$name：内核已经在启动时取消，发出一次停止请求', (tester) async {
        final rig = ShellRig();
        addTearDown(rig.dispose);
        rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
        await rig.pump(tester, width: width, height: height);
        expect(phase(tester), ConnectionPhase.connecting);
        await tester.tap(find.byType(PowerButton));
        await tester.pump();
        expect(rig.vpn.events.whereType<VpnStopRequested>(), hasLength(1));
        expect(rig.vpn.events.whereType<VpnStartRequested>(), isEmpty);
        // 正在断开时再点不做事
        rig.vpn.push(const VpnState(proxyState: ProxyStopping()));
        await tester.pump();
        await tester.pump();
        await tester.tap(find.byType(PowerButton), warnIfMissed: false);
        await tester.pump();
        expect(rig.vpn.events.whereType<VpnStopRequested>(), hasLength(1));
        rig.vpn.push(const VpnState());
        await tester.pump(const Duration(seconds: 1));
      }, variant: TargetPlatformVariant.only(TargetPlatform.android));
    }

    /// 点「连接」，启动请求已经发出、服务还没有反应；过 1 秒点取消。
    Future<ShellRig> cancelBeforeReaction(WidgetTester tester) async {
      freshGate = () async {};
      final rig = ShellRig();
      addTearDown(rig.dispose);
      await rig.pump(tester, width: 400);
      await tester.tap(find.byType(PowerButton));
      await tester.pump();
      await tester.pump();
      expect(rig.vpn.events.whereType<VpnStartRequested>(), hasLength(1));
      now = now.add(const Duration(seconds: 1));
      await tester.tap(find.byType(PowerButton));
      await tester.pump();
      expect(phase(tester), ConnectionPhase.idle);
      return rig;
    }

    testWidgets('启动请求已发出、服务还没有反应时取消：服务一开始启动就停下它', (tester) async {
      final rig = await cancelBeforeReaction(tester);
      // 服务还没有起来，这时发的停止请求没有人收：等它有反应再发
      rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
      await tester.pump();
      await tester.pump();
      expect(rig.vpn.events.whereType<VpnStopRequested>(), hasLength(1));
      rig.vpn.push(const VpnState());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('服务还没有反应时取消、又点连接：以最后一次为准，不停它', (tester) async {
      final rig = await cancelBeforeReaction(tester);
      now = now.add(const Duration(seconds: 1));
      await tester.tap(find.byType(PowerButton));
      await tester.pump();
      expect(phase(tester), ConnectionPhase.connecting);
      rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
      await tester.pump();
      await tester.pump();
      expect(rig.vpn.events.whereType<VpnStopRequested>(), isEmpty);
      expect(rig.vpn.events.whereType<VpnStartRequested>(), hasLength(1));
      rig.vpn.push(const VpnState());
      await tester.pump(const Duration(seconds: 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });
}
