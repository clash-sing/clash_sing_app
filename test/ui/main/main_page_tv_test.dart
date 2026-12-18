import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:clash_sing_app/src/ui/main/tv/main_page_tv.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';

/// MainPageTv 测试：覆盖 ResponsiveLayout 的 tvUI 分支接线、没有导航栏的结构，
/// 以及子页按返回键回主屏（不直接退出 App）。
void main() {
  /// 搭建与生产同构的 5-branch shell，强制 isTv=true 渲染 TV 形态
  Future<GoRouter> pumpMainPage(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final vpnBloc = VpnBloc(singBox: NoopFlutterSingBox());
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 1);
    addTearDown(profileCubit.close);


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

    await tester.pumpWidget(MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpnBloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
        ],
        child: MaterialApp.router(
          // 与生产一致：SnackBarUtil 通过全局 key 找 ScaffoldMessenger
          scaffoldMessengerKey: scaffoldMessengerKey,
          routerConfig: router,
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
        ),
      ));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('TV 形态没有导航栏：主屏是入口，其余分支是从主屏打开的子页', (tester) async {
    await pumpMainPage(tester);
    expect(find.byType(MainPageTv), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  testWidgets('子页按返回键回到主屏', (tester) async {
    final router = await pumpMainPage(tester);
    for (final path in ['/proxies', '/subs', '/settings', '/append_rules']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.toString(), path);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(router.routerDelegate.currentConfiguration.uri.toString(), '/', reason: '$path 按返回键应回主屏，不退出 App');
    }
  });

  testWidgets('在分支 Navigator 里推入的页面先按返回键退回子页，再按一次才回主屏', (tester) async {
    final router = await pumpMainPage(tester);
    router.go('/settings');
    await tester.pumpAndSettle();
    final settingsPage = tester.element(find.byType(Scaffold).last);
    Navigator.of(settingsPage).push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('pushed'))));
    await tester.pumpAndSettle();
    expect(find.text('pushed'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('pushed'), findsNothing);
    expect(router.routerDelegate.currentConfiguration.uri.toString(), '/settings');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.toString(), '/');
  });

  testWidgets('主屏按返回键不拦：交给系统（退出 App）', (tester) async {
    await pumpMainPage(tester);
    final scope = tester.widget<PopScope<Object?>>(find.byKey(const ValueKey('tv-shell-back')));
    expect(scope.canPop, isTrue);
  });
}
