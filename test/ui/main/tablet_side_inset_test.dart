import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_rig.dart';

/// 触控的宽屏（横放的手机、平板）：侧栏和页面离屏幕边多远。
void main() {
  setUp(SettingsStorage.mockInit);
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('左边有挖孔时：侧栏已经让开了，页面不再让一次', (tester) async {
    tester.view.padding = const FakeViewPadding(left: 54);
    tester.view.viewPadding = const FakeViewPadding(left: 54);
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 914);
    expect(tester.getRect(find.byType(SlideGrid).first).left, greaterThanOrEqualTo(54), reason: '侧栏让开挖孔');
    expect(MediaQuery.paddingOf(tester.element(find.byKey(pageBodyKey))).left, 0, reason: '页面不再让');
  }, variant: android);

  testWidgets('右边有系统栏时：页面照样让开', (tester) async {
    tester.view.padding = const FakeViewPadding(right: 48);
    tester.view.viewPadding = const FakeViewPadding(right: 48);
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 914);
    expect(MediaQuery.paddingOf(tester.element(find.byKey(pageBodyKey))).right, 48);
  }, variant: android);

  testWidgets('平板的侧栏离屏幕左边 14，和页面离右边一样', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1100);
    expect(tester.getRect(find.byType(SlideGrid).first).left, 14);
  }, variant: android);
}
