import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/main/tv/main_page_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// MainPageTv 的焦点：TV 没有导航栏，主屏是入口，其余分支是从主屏打开的子页。
///
/// - 打开一个分支（子页）时，焦点落在页面指定的默认项上；没有指定时落在第一个能聚焦的项上。
/// - 回到去过的分支时，焦点回到离开前的那一项（例如从子页回主屏，焦点回到打开它的那一行）。
/// - 子页按返回键回主屏。
void main() {
  /// 每个分支一页：主屏三张卡片；节点页的第二张卡片是默认项；订阅页不指定默认项
  Widget branchPage(String path) {
    Widget card(String label) => TvCard(onActivate: () {}, child: Text(label));
    final children = switch (path) {
      '/' => [card('home-a'), card('home-b'), card('home-c')],
      '/proxies' => [card('proxies-a'), TvDefaultFocus(child: card('proxies-default'))],
      _ => [card('$path-first'), card('$path-second')],
    };
    return Scaffold(body: Column(children: children));
  }

  Future<GoRouter> pumpMainPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainPageTv(navigationShell: shell),
          branches: [
            for (final path in ['/', '/proxies', '/subs', '/append_rules', '/settings'])
              StatefulShellBranch(
                routes: [GoRoute(path: path, builder: (c, s) => branchPage(path))],
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      localizationsDelegates: S.localizationsDelegates,
      supportedLocales: S.supportedLocales,
    ));
    await tester.pumpAndSettle();
    return router;
  }

  bool focused(WidgetTester tester, String label) => Focus.of(tester.element(find.text(label))).hasFocus;

  testWidgets('启动时焦点落在主屏第一个能聚焦的项上', (tester) async {
    await pumpMainPage(tester);
    expect(focused(tester, 'home-a'), isTrue);
  });

  testWidgets('打开子页：焦点落在页面指定的默认项上', (tester) async {
    final router = await pumpMainPage(tester);
    router.go('/proxies');
    await tester.pumpAndSettle();
    expect(focused(tester, 'proxies-default'), isTrue);
  });

  testWidgets('打开没有指定默认项的子页：焦点落在第一个能聚焦的项上', (tester) async {
    final router = await pumpMainPage(tester);
    router.go('/subs');
    await tester.pumpAndSettle();
    expect(focused(tester, '/subs-first'), isTrue);
  });

  testWidgets('从子页回主屏：焦点回到离开前的那一项', (tester) async {
    final router = await pumpMainPage(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(tester, 'home-b'), isTrue);

    router.go('/subs');
    await tester.pumpAndSettle();
    expect(focused(tester, '/subs-first'), isTrue);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.toString(), '/');
    expect(focused(tester, 'home-b'), isTrue, reason: '回到主屏时焦点应回到打开子页的那一行');
  });

  testWidgets('再次打开去过的子页：焦点回到上次离开时的那一项', (tester) async {
    final router = await pumpMainPage(tester);
    router.go('/subs');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(focused(tester, '/subs-second'), isTrue);

    router.go('/');
    await tester.pumpAndSettle();
    router.go('/subs');
    await tester.pumpAndSettle();
    expect(focused(tester, '/subs-second'), isTrue);
  });
}
