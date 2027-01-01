import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart' show desktopHomeShowsFailure;
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../main/shell_rig.dart';
import 'desktop_home_rig.dart';

/// 鼠标操作的平台的主页，没连上的样子：「看日志」在「重试」旁边，原因可以选中复制。
void main() {
  const retry = ValueKey('home-idle-connect');
  const logs = ValueKey('home-idle-logs');
  const reason = ValueKey('home-idle-reason');

  setUp(SettingsStorage.mockInit);
  tearDown(() => DesktopLog.failureReason.value = null);

  Future<DesktopHomeRig> open(WidgetTester tester, {Size size = const Size(700, 700), VoidCallback? onLogs}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig();
    addTearDown(rig.dispose);
    DesktopLog.failureReason.value = 'start service: node-a: invalid uuid';
    rig.vpn.push(const VpnState(failure: VpnErrorKind.other));
    await tester.pump();
    await tester.pumpWidget(rig.page(openLogs: onLogs));
    await tester.pumpAndSettle();
    return rig;
  }

  testWidgets('「看日志」和「重试」并排，一样大，点了去日志；窗口最窄时也在', (tester) async {
    var opened = 0;
    for (final size in const [Size(638, 660), Size(448, 560)]) {
      await open(tester, size: size, onLogs: () => opened++);
      expect(tester.getCenter(find.byKey(logs)).dy, tester.getCenter(find.byKey(retry)).dy);
      expect(tester.getSize(find.byKey(logs)), tester.getSize(find.byKey(retry)));
      expect(tester.getRect(find.byKey(logs)).left, greaterThan(tester.getRect(find.byKey(retry)).right));
      await tester.tap(find.byKey(logs));
      await tester.pump();
    }
    expect(opened, 2);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('没有失败：没有「看日志」', (tester) async {
    final rig = await open(tester, onLogs: () {});
    rig.vpn.push(const VpnState());
    await tester.pumpAndSettle();
    expect(find.byKey(logs), findsNothing);
    expect(find.byKey(retry), findsOneWidget);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('原因用鼠标选中以后能复制', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await open(tester);
    final box = tester.getRect(find.byKey(reason));
    final mouse = await tester.startGesture(box.centerLeft + const Offset(1, 0), kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await tester.pump();
    await mouse.moveTo(box.centerRight - const Offset(1, 0));
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();
    final mod = defaultTargetPlatform == TargetPlatform.macOS ? LogicalKeyboardKey.meta : LogicalKeyboardKey.control;
    await tester.sendKeyDownEvent(mod);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    await tester.sendKeyUpEvent(mod);
    await tester.pump();
    expect(copied, 'start service: node-a: invalid uuid');
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('右键：菜单和应用里别的右键菜单是一个样子，「复制」（Mac 上写「拷贝」）复制整条原因，不用先选中', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await open(tester);
    final box = tester.getRect(find.byKey(reason));
    await tester.tapAt(box.center, buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    final menu = find.byKey(const ValueKey('text-menu'));
    expect(menu, findsOneWidget);
    expect(tester.widget<Material>(menu).shape, Theme.of(tester.element(menu)).popupMenuTheme.shape);
    final copy = defaultTargetPlatform == TargetPlatform.macOS ? '拷贝' : '复制';
    await tester.tap(find.descendant(of: menu, matching: find.text(copy)));
    await tester.pumpAndSettle();
    expect(copied, 'start service: node-a: invalid uuid');
    expect(menu, findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('主页上侧栏不再放「看日志」；别的页照常有', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 900);
    rig.vpn.push(const VpnState(failure: VpnErrorKind.other));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('desktop-status-logs')), findsNothing);
    await tester.tap(find.text('节点'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('desktop-status-logs')), findsOneWidget);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('主页露在外面时记着「原因看得见」：切到别的页、主页拆掉、还没有订阅时不算', (tester) async {
    final rig = await open(tester);
    await tester.pumpWidget(TickerMode(enabled: true, child: rig.page()));
    await tester.pump();
    await tester.pumpWidget(TickerMode(enabled: true, child: rig.page()));
    expect(desktopHomeShowsFailure.value, isTrue);
    // 别的页在前面时，主页所在的那一支动画停掉（和主框架的做法一样）
    await tester.pumpWidget(TickerMode(enabled: false, child: rig.page()));
    await tester.pump();
    expect(desktopHomeShowsFailure.value, isFalse);
    await tester.pumpWidget(TickerMode(enabled: true, child: rig.page()));
    await tester.pump();
    expect(desktopHomeShowsFailure.value, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(desktopHomeShowsFailure.value, isFalse);

    final empty = DesktopHomeRig(profileId: 0);
    addTearDown(empty.dispose);
    await tester.pumpWidget(empty.page());
    await tester.pumpAndSettle();
    expect(desktopHomeShowsFailure.value, isFalse);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('触控的平台上不算：那里的原因写在别处', (tester) async {
    await open(tester);
    expect(desktopHomeShowsFailure.value, isFalse);
  });
}
