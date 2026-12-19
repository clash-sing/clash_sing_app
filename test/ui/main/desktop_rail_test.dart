import 'package:clash_sing_app/src/desktop/initial_window.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/floating_bar.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_rig.dart';

/// 鼠标操作的平台上窗口窄于 720：侧栏还在，只剩图标。
void main() {
  late ShellRig rig;
  setUp(() {
    SettingsStorage.mockInit();
    rig = ShellRig();
  });
  tearDown(() => rig.dispose());

  final sidebar = find.byType(DesktopSidebar);
  final connect = find.byType(ConnectSwitch);

  testWidgets('窗口拖窄：侧栏收成图标，不换成手机的底部栏；拖宽又写出名称', (tester) async {
    await rig.pump(tester, width: 1000);
    expect(tester.getSize(sidebar).width, DesktopSidebar.width);
    expect(find.text('订阅'), findsOneWidget);
    final page = tester.element(find.byKey(pageBodyKey));

    tester.view.physicalSize = const Size(600, 700);
    await tester.pump();
    expect(tester.getSize(sidebar).width, DesktopSidebar.railWidth);
    expect(find.byType(FloatingBar), findsNothing);
    expect(find.text('订阅'), findsNothing);
    expect(tester.getTopLeft(find.byKey(pageBodyKey)).dx, DesktopSidebar.railWidth);
    expect(tester.element(find.byKey(pageBodyKey)), same(page), reason: '页面没有重建');

    tester.view.physicalSize = const Size(1000, 700);
    await tester.pump();
    expect(find.text('订阅'), findsOneWidget);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('图标侧栏在最窄的窗口里：图标和连接开关都放得下，底色从开关的中心铺开', (tester) async {
    await rig.pump(tester, width: minimumWindowSize.width);
    expect(tester.takeException(), isNull);
    final box = tester.getRect(sidebar);
    final toggle = tester.getRect(connect);
    expect(toggle.left, greaterThanOrEqualTo(box.left));
    expect(toggle.right, lessThanOrEqualTo(box.right));
    const center = DesktopSidebar.railSwitchCenter;
    expect(toggle.center, offsetMoreOrLessEquals(Offset(center.dx, 700 - center.dy), epsilon: 0.5));
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('宽侧栏：底色也是从开关的中心铺开', (tester) async {
    await rig.pump(tester, width: 1000);
    const center = DesktopSidebar.switchCenter;
    expect(tester.getCenter(connect), offsetMoreOrLessEquals(Offset(center.dx, 700 - center.dy), epsilon: 0.5));
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('图标侧栏：鼠标停在图标上，名称出现在它的右边；点了换页', (tester) async {
    await rig.pump(tester, width: 600);
    final handle = tester.ensureSemantics();
    final item = find.bySemanticsLabel('订阅');
    expect(item, findsOneWidget);
    final at = tester.getCenter(item);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: at);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getTopLeft(find.text('订阅')).dx, greaterThan(DesktopSidebar.railWidth - 8));
    await mouse.removePointer();
    await tester.tapAt(at);
    await tester.pumpAndSettle();
    expect(tester.widget<DesktopSidebar>(sidebar).index, 2);
    handle.dispose();
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('触控的平台不变：窄屏仍是底部栏', (tester) async {
    await rig.pump(tester, width: 600);
    expect(find.byType(FloatingBar), findsOneWidget);
    expect(sidebar, findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
