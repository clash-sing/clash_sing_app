import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';

/// MainPageTv 测试：覆盖 ResponsiveLayout 的 tvUI 分支接线、
/// rail 四入口与 shell branch 的映射（appendRules 无入口）、
/// 以及 deep link 落在未入口 branch 时 rail 选中的回退行为。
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

    final container = ProviderContainer();
    addTearDown(container.dispose);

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

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MultiBlocProvider(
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
      ),
    ));
    await tester.pumpAndSettle();
    return router;
  }

  testWidgets('TV 形态渲染 NavigationRail 且为四个入口', (tester) async {
    await pumpMainPage(tester);

    expect(find.byType(NavigationRail), findsOneWidget);
    // rail 四入口：material_ui 的 rail 把 destination 转为内部 _RailDestination，
    // 树中查不到 NavigationRailDestination，改从 widget 配置断言数量与文案
    final rail = tester.widget<NavigationRail>(find.byType(NavigationRail));
    expect(rail.destinations.length, 4, reason: 'appendRules 不入口');
    expect(find.text('Homepage'), findsOneWidget);
    expect(find.text('Outbounds'), findsOneWidget);
    expect(find.text('Subscriptions'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Append rules'), findsNothing, reason: 'appendRules 在 TV 无入口');
  });

  testWidgets('rail 入口映射到正确 branch（rail 3 = settings = branch 4）', (tester) async {
    final router = await pumpMainPage(tester);

    // 初始在 home branch（branch 0），rail 选中第一项
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      0,
    );

    // 点第 4 个入口（rail 3）：应跳 branch 4（/settings），而非 branch 3（/append_rules）
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.toString(), '/settings');
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      3,
    );

    // 点第 3 个入口（rail 2）：应跳 branch 2（/subs）
    await tester.tap(find.text('Subscriptions'));
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.toString(), '/subs');
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      2,
    );
  });

  testWidgets('deep link 到未入口 branch（append_rules）时 rail 选中回退 0', (tester) async {
    final router = await pumpMainPage(tester);

    // branch 3 不在 rail 映射 [0,1,2,4] 内，rail 选中回退 0 而非越界
    router.go('/append_rules');
    await tester.pumpAndSettle();
    expect(router.routerDelegate.currentConfiguration.uri.toString(), '/append_rules');
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      0,
      reason: 'currentIndex=3 不在映射内，rail 选中应回退 0',
    );
  });
}

// 页面级依赖由 BlocProvider 提供，不再需要 StateWrapperVM 替身。
