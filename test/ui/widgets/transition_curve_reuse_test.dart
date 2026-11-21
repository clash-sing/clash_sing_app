import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/morph_switch.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 过渡用的曲线对象挂在它的父动画上，只有释放才摘下来：一条过渡从头到尾用同一个，
/// 不随着每一次重建再建新的。
void main() {
  Widget page(bool second, int tick) => MaterialApp(
    home: Scaffold(
      body: MorphSwitch(
        stateKey: second,
        // tick 只为了让这一层重建
        child: second ? Text('new $tick', key: const ValueKey('new')) : Text('old $tick', key: const ValueKey('old')),
      ),
    ),
  );

  Animation<double> opacityOver(WidgetTester tester, String key) => tester
      .widget<FadeTransition>(find.ancestor(of: find.byKey(ValueKey(key)), matching: find.byType(FadeTransition)).first)
      .opacity;

  testWidgets('两种版式之间的过渡：途中重建几次，淡入、淡出用的动画对象还是原来那一个', (tester) async {
    await tester.pumpWidget(page(false, 0));
    await tester.pumpWidget(page(true, 0));
    await tester.pump(const Duration(milliseconds: 20));
    final fadeIn = opacityOver(tester, 'new');
    final fadeOut = opacityOver(tester, 'old');
    for (var tick = 1; tick <= 5; tick++) {
      await tester.pumpWidget(page(true, tick));
      await tester.pump(const Duration(milliseconds: 20));
      expect(identical(opacityOver(tester, 'new'), fadeIn), isTrue, reason: '淡入的曲线不应随重建新建（第 $tick 次重建）');
      expect(identical(opacityOver(tester, 'old'), fadeOut), isTrue, reason: '淡出的曲线不应随重建新建（第 $tick 次重建）');
    }
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('old')), findsNothing);
    expect(opacityOver(tester, 'new').value, 1);
  });

  testWidgets('两种版式之间连着换两次：第二次过渡照常淡入淡出', (tester) async {
    await tester.pumpWidget(page(false, 0));
    await tester.pumpWidget(page(true, 0));
    await tester.pumpAndSettle();
    await tester.pumpWidget(page(false, 1));
    await tester.pump(const Duration(milliseconds: 20));
    expect(opacityOver(tester, 'old').value, 0);
    expect(opacityOver(tester, 'new').value, lessThanOrEqualTo(1));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('new')), findsNothing);
    expect(opacityOver(tester, 'old').value, 1);
  });

  testWidgets('桌面的表单对话框：重建过渡时用的是同一个曲线对象', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(theme: lightTheme, navigatorKey: nav, home: const Scaffold(body: Text('后面的页面'))),
      );
      final route =
          const DesktopDialogPage<void>(child: Scaffold(body: Text('表单'))).createRoute(nav.currentContext!)
              as DesktopDialogRoute<void>;
      nav.currentState!.push(route);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final context = tester.element(find.text('表单'));
      Animation<double> built() =>
          (route.buildTransitions(context, route.animation!, route.secondaryAnimation!, const SizedBox())
                  as FadeTransition)
              .opacity;
      final first = built();
      expect(identical(built(), first), isTrue, reason: '对话框的过渡曲线不应每次重建都新建');
      expect(first.value, inExclusiveRange(0, 1));
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.text('表单'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
