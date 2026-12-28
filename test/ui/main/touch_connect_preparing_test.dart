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
    testWidgets('$name：点了电源键马上是连接中；检查走完之前再点不重走，只发一次启动请求', (tester) async {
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
}
