import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// MainPageMobile 测试：底部导航五个入口都带文字标签，
/// 不靠图标猜含义（图标含义不直观：订阅用的是视频订阅图标）。
void main() {
  /// 搭建与生产同构的 5-branch shell，手机宽度渲染 mobile 形态
  Future<void> pumpMainPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainPage(navigationShell: shell),
          branches: [
            for (final path in ['/', '/proxies', '/subs', '/append_rules', '/settings'])
              StatefulShellBranch(
                routes: [GoRoute(path: path, builder: (c, s) => const Scaffold())],
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(
        scaffoldMessengerKey: scaffoldMessengerKey,
        routerConfig: router,
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('手机形态底部导航的五个入口都显示文字标签', (tester) async {
    await pumpMainPage(tester);

    expect(find.byType(NavigationBar), findsOneWidget);
    // 标签即使隐藏也留在组件树里，find.text 查不出是否可见，所以同时断言显示方式
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).labelBehavior,
      NavigationDestinationLabelBehavior.alwaysShow,
    );
    for (final label in ['Homepage', 'Outbounds', 'Subscriptions', 'Append rules', 'Settings']) {
      expect(find.text(label), findsOneWidget, reason: '「$label」应以文字显示在导航栏');
    }
  });

  testWidgets('点文字标签切换到对应 branch', (tester) async {
    await pumpMainPage(tester);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex, 4);
  });
}
