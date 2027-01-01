import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/main/mobile/wash_background.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_rig.dart';

/// 平板（触控）走带侧栏的框架：页面区多宽、导航项多高、弹出键盘时侧栏怎么样。
void main() {
  setUp(SettingsStorage.mockInit);

  double pageWidth(WidgetTester tester) => tester.getSize(find.byType(Scaffold).last).width;

  Future<void> goTo(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('横屏：每一页都拿到整个页面区，换到附加规则时也不变（盖住的主页不重排）', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1280);
    const full = 1280 - DesktopSidebar.width;
    expect(pageWidth(tester), full, reason: '主页');
    await goTo(tester, '订阅');
    expect(pageWidth(tester), full, reason: '订阅');
    await goTo(tester, '设置');
    expect(pageWidth(tester), full, reason: '设置');
    // 导航和那一页的标题同一个叫法
    await goTo(tester, '附加规则');
    expect(pageWidth(tester), full, reason: '附加规则');
    expect(find.text('规则'), findsNothing);
  });

  testWidgets('页面区放不下两栏（700 以下）：仍限到 640', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 890);
    expect(pageWidth(tester), 640);
  });

  testWidgets('侧栏的导航项高 48', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1280);
    final step = tester.getCenter(find.text('订阅')).dy - tester.getCenter(find.text('节点')).dy;
    // 两项中心的距离是一项的高加一道缝（4）
    expect(step, 52);
  });

  testWidgets('弹出键盘：侧栏不被压扁，导航项和电源键留在原位；页面让开键盘', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1280);
    final side = tester.getRect(find.byType(DesktopSidebar)), power = tester.getRect(find.byType(PowerButton));
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    expect(tester.getRect(find.byType(DesktopSidebar)), side);
    expect(tester.getRect(find.byType(PowerButton)), power);
    final inner = tester.element(find.byType(Scaffold).last);
    expect(MediaQuery.viewInsetsOf(inner).bottom, 300, reason: '页面自己的 Scaffold 要拿到键盘的高度');
    expect(tester.getSize(find.byType(Scaffold).last).height, 700, reason: '页面仍按整个窗口的高度排');
    expect(tester.getSize(find.byKey(pageBodyKey)).height, 400, reason: '页面的内容区正好让开一次键盘');
  });

  testWidgets('底部有系统栏时弹出键盘：电源键不往下移，底色铺开的起点也不动', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1280);
    tester.view.padding = const FakeViewPadding(bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(bottom: 24);
    await tester.pump();
    // 底色铺开的起点，从左上角量
    Offset origin() {
      final wash = find.byType(WashBackground);
      return tester.getRect(wash).bottomRight - tester.widget<WashBackground>(wash).origin;
    }

    final power = tester.getRect(find.byType(PowerButton));
    expect(origin(), power.center);
    // 键盘盖住系统栏：padding 的底部变成 0，viewPadding 不变
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    tester.view.padding = FakeViewPadding.zero;
    await tester.pump();
    expect(tester.getRect(find.byType(PowerButton)), power, reason: '弹出键盘时电源键留在原位');
    expect(origin(), power.center, reason: '底色仍从电源键铺开');
  });

  testWidgets('键盘弹着的时候出提示：提示在键盘上面，不被盖住', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1280);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pump();
    SnackBarUtil.show('提示');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.getRect(find.text('提示')).bottom, lessThan(700 - 300));
    await tester.pumpWidget(const SizedBox());
  });
}
