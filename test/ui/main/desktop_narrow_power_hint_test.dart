import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_hint.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_rig.dart';

/// 「没给 VPN 权限」的提示条只在手机主框架的电源键上方写得出原因时才不弹（见 VpnErrorListener）。
/// 那个条件由手机主框架的电源键提示报上来；鼠标操作的平台上窗口再窄也是桌面框架，不挂它，
/// 所以条件一直不成立，提示条照弹。
void main() {
  late ShellRig rig;
  setUp(() {
    SettingsStorage.mockInit();
    powerHintCanShowFailure.value = false;
    rig = ShellRig();
  });
  tearDown(() async {
    powerHintCanShowFailure.value = false;
    await rig.dispose();
  });

  testWidgets('鼠标操作的平台、窗口窄于 720、在主页、有订阅：不报「电源键上方写得出原因」', (tester) async {
    await rig.pump(tester, width: 600);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PowerHintHost), findsNothing);
    expect(powerHintCanShowFailure.value, isFalse);
  }, variant: TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('对照：触控的平台同样宽度是手机主框架，报上来', (tester) async {
    await rig.pump(tester, width: 600);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PowerHintHost), findsOneWidget);
    expect(powerHintCanShowFailure.value, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
