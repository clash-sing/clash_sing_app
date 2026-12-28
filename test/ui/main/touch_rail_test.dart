import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_rig.dart';

/// 横放的手机：屏幕矮，带字的侧栏放不下几项，换成只有图标的窄栏。
void main() {
  setUp(SettingsStorage.mockInit);
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  Future<ShellRig> land(WidgetTester tester, {double height = 412, double width = 914, ProxyState? state}) async {
    tester.view.padding = const FakeViewPadding(left: 54, top: 24, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(left: 54, top: 24, bottom: 24);
    final rig = ShellRig();
    addTearDown(rig.dispose);
    if (state != null) rig.vpn.push(rig.vpn.state.copyWith(proxyState: state));
    await rig.pump(tester, width: width, height: height);
    return rig;
  }

  Rect nav(WidgetTester tester) => tester.getRect(find.byType(Scrollable).first);

  testWidgets('横放的手机：侧栏只有图标，五个页面都看得见，页面多出地方', (tester) async {
    await land(tester);
    expect(tester.getSize(find.byType(DesktopSidebar)).width, 54 + DesktopSidebar.railWidth);
    expect(find.text('节点'), findsNothing);
    final view = nav(tester);
    for (final icon in [CsIconsFilled.home, CsIcons.bookmark, CsIcons.playlistAdd, CsIcons.settings]) {
      final at = tester.getRect(find.byIcon(icon));
      expect(at.top >= view.top && at.bottom <= view.bottom, isTrue, reason: '$icon $at 在 $view 里');
    }
    expect(tester.getRect(find.byKey(pageBodyKey)).left, 54 + DesktopSidebar.railWidth);
  }, variant: android);

  testWidgets('选中的一项自己滚进来：再矮的屏也看得见', (tester) async {
    await land(tester, height: 330);
    // 从别处换到设置页（系统菜单、返回键都会这样换页）
    final sidebar = tester.widget<DesktopSidebar>(find.byType(DesktopSidebar));
    sidebar.onDestination(4);
    await tester.pumpAndSettle();
    final view = nav(tester), at = tester.getRect(find.byIcon(CsIconsFilled.settings));
    expect(at.top >= view.top && at.bottom <= view.bottom, isTrue, reason: '$at 在 $view 里');
  }, variant: android);

  testWidgets('图标没有字：读屏照样有名字，可点的不小于 48', (tester) async {
    final semantics = tester.ensureSemantics();
    await land(tester);
    for (final name in ['主页', '节点', '订阅', '附加规则', '设置', '日志']) {
      final node = find.bySemanticsLabel(name);
      expect(node, findsOneWidget, reason: name);
      final size = tester.getSemantics(node).rect.size;
      expect(size.width >= 48 && size.height >= 48, isTrue, reason: '$name $size');
    }
    semantics.dispose();
  }, variant: android);

  testWidgets('连没连上写成字，电源键完整露出，字不压着键', (tester) async {
    await land(tester);
    final word = tester.getRect(find.text('未连接')), key = tester.getRect(find.byType(PowerButton));
    expect(word.bottom <= key.top, isTrue);
    expect(key.bottom <= 412 - 24, isTrue);
    expect((word.center.dx - key.center.dx).abs(), lessThan(1));
  }, variant: android);

  testWidgets('没连上：原因写在页面下面，不藏起来；换到别的页也在', (tester) async {
    final rig = await land(tester);
    expect(find.byKey(const ValueKey('desktop-status-failure')), findsNothing);
    rig.vpn.push(rig.vpn.state.copyWith(proxyState: const ProxyStopped(), failure: VpnErrorKind.configMissing));
    await tester.pump(const Duration(milliseconds: 500));
    final reason = find.byKey(const ValueKey('desktop-status-failure'));
    Rect at() => tester.getRect(reason);
    expect(at().left, greaterThan(54 + DesktopSidebar.railWidth));
    expect(at().bottom, lessThanOrEqualTo(412 - 24));
    expect(tester.getRect(find.byKey(pageBodyKey)).bottom, lessThanOrEqualTo(at().top));
    tester.widget<DesktopSidebar>(find.byType(DesktopSidebar)).onDestination(1);
    await tester.pump(const Duration(milliseconds: 500));
    expect(reason, findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  }, variant: android);

  testWidgets('没连上又说不出原因：写怎么办，不把「连接失败」再写一遍', (tester) async {
    final rig = await land(tester);
    rig.vpn.push(rig.vpn.state.copyWith(proxyState: const ProxyStopped(), failure: VpnErrorKind.other));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('连接失败'), findsOneWidget);
    expect(find.text('再点一次重试'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  }, variant: android);

  testWidgets('平板和竖着的手机不变', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1100, height: 700);
    expect(tester.getSize(find.byType(DesktopSidebar)).width, DesktopSidebar.width);
    expect(find.byType(SlideGrid), findsOneWidget);
  }, variant: android);
}
