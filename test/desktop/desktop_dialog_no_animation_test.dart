import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 系统关了动画时，鼠标操作的平台上的两种对话框直接出现、直接收掉，和窗口顶条的压暗同步。
void main() {
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
  final nav = GlobalKey<NavigatorState>();
  final body = find.text('表单');

  setUp(() => DesktopDialogRoute.open.value = 0);

  Widget app({required bool still, Widget home = const Scaffold()}) => MaterialApp(
    theme: lightTheme,
    navigatorKey: nav,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: still),
      child: child!,
    ),
    home: home,
  );

  /// 内容外面的几层淡入合起来有多深；没有淡入就是 1。
  double opacity(WidgetTester tester) => tester
      .widgetList<FadeTransition>(find.ancestor(of: body, matching: find.byType(FadeTransition)))
      .fold(1, (all, fade) => all * fade.opacity.value);

  void openPage() => nav.currentState!.push(
    const DesktopDialogPage<void>(child: Scaffold(body: Text('表单'))).createRoute(nav.currentContext!),
  );
  void openPanel() => showDesktopDialog<void>(
    nav.currentState!.overlay!.context,
    builder: (_) => const DesktopPanel(name: 'x', title: '表单'),
  );

  for (final (name, open) in [('二级页面的对话框', openPage), ('小对话框', openPanel)]) {
    testWidgets('$name，系统关了动画：打开的第一帧就完全不透明，关上马上没有', (tester) async {
      await tester.pumpWidget(app(still: true));
      open();
      await tester.pump();
      expect(opacity(tester), 1, reason: '系统关了动画时对话框不应当淡入');
      expect(DesktopDialogRoute.open.value, 1);
      nav.currentState!.pop();
      await tester.pump();
      await tester.pump();
      expect(body, findsNothing, reason: '系统关了动画时对话框不应当淡出');
      expect(DesktopDialogRoute.open.value, 0);
      expect(tester.takeException(), isNull);
    }, variant: desktop);

    testWidgets('$name，动画开着：打开、关上都有过渡', (tester) async {
      await tester.pumpWidget(app(still: false));
      open();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(opacity(tester), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(opacity(tester), 1);
      nav.currentState!.pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      expect(opacity(tester), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(body, findsNothing);
      expect(DesktopDialogRoute.open.value, 0);
    }, variant: desktop);
  }

  testWidgets('页面表里加上、去掉这一页，系统关了动画：直接出现、直接没有，数也还回去', (tester) async {
    Widget pages({required bool dialog}) => app(
      still: true,
      home: Navigator(
        pages: [
          const MaterialPage<void>(child: Scaffold(body: Text('后面的页面'))),
          if (dialog) const DesktopDialogPage<void>(child: Scaffold(body: Text('表单'))),
        ],
        onDidRemovePage: (_) {},
      ),
    );
    await tester.pumpWidget(pages(dialog: false));
    await tester.pumpWidget(pages(dialog: true));
    await tester.pump();
    expect(opacity(tester), 1, reason: '系统关了动画时对话框不应当淡入');
    expect(DesktopDialogRoute.open.value, 1);
    await tester.pumpWidget(pages(dialog: false));
    await tester.pump();
    await tester.pump();
    expect(body, findsNothing, reason: '系统关了动画时对话框不应当淡出');
    expect(DesktopDialogRoute.open.value, 0);
    expect(tester.takeException(), isNull);
  }, variant: desktop);
}
