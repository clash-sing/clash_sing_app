import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app() => MaterialApp(
  theme: lightTheme,
  home: Navigator(
    pages: const [
      MaterialPage<void>(child: Scaffold(body: Center(child: Text('后面的页面')))),
      DesktopDialogPage<void>(child: Scaffold(body: Center(child: Text('表单')))),
    ],
    onDidRemovePage: (_) {},
  ),
);

void main() {
  testWidgets('鼠标操作的平台：二级页面是一块居中的对话框，后面的页面还在', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      expect(find.text('后面的页面'), findsOneWidget);
      final panel = tester.getRect(find.byKey(const ValueKey('desktop-dialog-panel')));
      expect(panel.width, lessThanOrEqualTo(DesktopDialogPage.maxWidth));
      expect(panel.height, lessThan(800));
      expect(panel.center.dx, closeTo(500, 1));
      expect(panel.contains(tester.getCenter(find.text('表单'))), isTrue);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台：对话框打开时只淡入，大小不变', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(theme: lightTheme, navigatorKey: nav, home: const Scaffold()));
      const page = DesktopDialogPage<void>(child: Scaffold(body: Text('表单')));
      nav.currentState!.push(page.createRoute(nav.currentContext!));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      final panel = find.byKey(const ValueKey('desktop-dialog-panel'));
      // 面板外面的几层淡入合起来有多深；没有淡入就是 1
      double opacity() => tester
          .widgetList<FadeTransition>(find.ancestor(of: panel, matching: find.byType(FadeTransition)))
          .fold(1, (all, fade) => all * fade.opacity.value);
      final first = tester.getRect(panel);
      expect(opacity(), inExclusiveRange(0, 1), reason: '打开的途中是半透明的');
      await tester.pumpAndSettle();
      expect(first, tester.getRect(panel));
      expect(opacity(), 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('触控的平台：还是整页，后面的页面不在画面里', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    try {
      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();
      expect(find.text('后面的页面'), findsNothing);
      expect(find.byKey(const ValueKey('desktop-dialog-panel')), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('开着几块对话框有一个数：推进来加一，返回减一；窗口顶条看它来跟着压暗', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      expect(DesktopDialogRoute.open.value, 0);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          navigatorKey: nav,
          home: const Scaffold(body: Text('后面的页面')),
        ),
      );
      nav.currentState!.push(const DesktopDialogPage<void>(child: Scaffold(body: Text('表单'))).createRoute(nav.currentContext!));
      await tester.pumpAndSettle();
      expect(DesktopDialogRoute.open.value, 1);
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(DesktopDialogRoute.open.value, 0);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
