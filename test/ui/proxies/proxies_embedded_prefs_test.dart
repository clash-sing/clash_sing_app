import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../home/desktop_home_rig.dart';

/// 平板的主页嵌着一份节点列表，节点页是另一份，两份都留在树里：在节点页改了排序或视图，
/// 回到主页时主页那一份也要照新的排。
void main() {
  setUp(SettingsStorage.mockInit);

  const nodes = ['node-2', 'node-0', 'node-3', 'node-1'];
  const byName = ['node-0', 'node-1', 'node-2', 'node-3'];
  const split = Size(1064, 752), stacked = Size(584, 1232);

  /// 和应用里一样的导航分支：没显示的那一支留在树里。两支的页面都是 const，切换时不会被外面重建。
  Future<GoRouter> pump(
    WidgetTester tester,
    Size size, {
    required bool connected,
    Widget first = const HomePageMobile(),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    final rig = DesktopHomeRig(nodes: nodes);
    addTearDown(rig.dispose);
    final proxies = ProxiesCubit(
      vpnBloc: rig.vpn,
      profileCubit: rig.profile,
      subscriptionItemCubit: rig.subscription,
      groupCubit: rig.group,
    );
    addTearDown(proxies.close);
    if (connected) rig.vpn.push(connectedState());
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => DesktopShellScope(child: shell),
          branches: [
            StatefulShellBranch(routes: [GoRoute(path: '/', builder: (_, _) => first)]),
            StatefulShellBranch(routes: [GoRoute(path: '/proxies', builder: (_, _) => const ProxiesPageMobile())]),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: rig.vpn),
          BlocProvider<ProfileCubit>.value(value: rig.profile),
          BlocProvider<SubscriptionItemCubit>.value(value: rig.subscription),
          BlocProvider<GroupCubit>.value(value: rig.group),
          BlocProvider<HomeProxiesCubit>.value(value: rig.proxies),
          BlocProvider<HomeConnectCubit>.value(value: rig.connect),
          BlocProvider<WindowsServiceCubit>.value(value: rig.windowsService),
          BlocProvider<ProxiesCubit>.value(value: proxies),
        ],
        child: MaterialApp.router(
          theme: lightTheme,
          routerConfig: router,
          locale: const Locale('zh'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return router;
  }

  Future<void> go(WidgetTester tester, GoRouter router, String path) async {
    router.go(path);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.tap(target);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  /// 现在显示的节点：从上到下、从左到右的名字，和一共排了几列。
  (List<String>, int) shown(WidgetTester tester) {
    final tiles = [
      for (final e in find.byType(ProxyTile).evaluate())
        ((e.widget as ProxyTile).name, tester.getTopLeft(find.byWidget(e.widget))),
    ]..sort((a, b) => a.$2.dy != b.$2.dy ? a.$2.dy.compareTo(b.$2.dy) : a.$2.dx.compareTo(b.$2.dx));
    return ([for (final t in tiles) t.$1], {for (final t in tiles) t.$2.dx}.length);
  }

  for (final (layout, size) in [('两栏', split), ('一列', stacked)]) {
    for (final connected in [false, true]) {
      final name = '主页$layout、${connected ? '已连接' : '没连接'}';

      testWidgets('回到主页时按新的偏好排：$name，节点页的菜单里改成按名称', (tester) async {
        final router = await pump(tester, size, connected: connected);
        expect(shown(tester).$1, nodes);
        await go(tester, router, '/proxies');
        await tap(tester, find.byKey(const ValueKey('proxies-sort-inline')));
        await tap(tester, find.text('名称').last);
        expect(SettingsStorage().proxiesSortMode, ProxiesSortMode.name);
        await go(tester, router, '/');
        expect(shown(tester).$1, byName, reason: '主页的节点要和节点页一样按名称排');
      });

      testWidgets('回到主页时按新的偏好排：$name，节点页的工具栏改成单列', (tester) async {
        final router = await pump(tester, size, connected: connected);
        expect(shown(tester).$2, greaterThan(1));
        await go(tester, router, '/proxies');
        await tap(tester, find.byKey(const ValueKey('proxies-view-inline')));
        await tap(tester, find.text('单列').last);
        expect(SettingsStorage().proxiesViewMode, 1);
        await go(tester, router, '/');
        expect(shown(tester).$2, 1, reason: '主页的节点要和节点页一样排成单列');
      });
    }
  }

  testWidgets('回到主页时按新的偏好排：窄的节点页上在「…」面板里改', (tester) async {
    final router = await pump(tester, const Size(480, 1232), connected: false);
    expect(shown(tester).$2, greaterThan(1));
    await go(tester, router, '/proxies');
    await tap(tester, find.byKey(const ValueKey('proxies-more')));
    final panel = find.byType(ProxiesViewOptions);
    await tap(tester, find.descendant(of: panel, matching: find.text('单列')));
    await tap(tester, find.descendant(of: panel, matching: find.text('名称')));
    // 点面板外面收起
    await tester.tapAt(const Offset(240, 20));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(panel, findsNothing);
    await go(tester, router, '/');
    expect(shown(tester).$2, 1, reason: '主页的节点要和节点页一样排成单列');
    expect(shown(tester).$1, byName);
  });

  testWidgets('回到主页时按新的偏好排：只放嵌入的那一份，藏起来时两个偏好都改', (tester) async {
    final router = await pump(
      tester,
      split,
      connected: false,
      first: const ProxiesPageMobile(embedded: true, group: 'proxy'),
    );
    final before = shown(tester);
    expect(before.$1, nodes);
    expect(before.$2, greaterThan(1));
    await go(tester, router, '/proxies');
    SettingsStorage().proxiesViewMode = 1;
    SettingsStorage().proxiesSortMode = ProxiesSortMode.name;
    await go(tester, router, '/');
    expect(shown(tester), isA<(List<String>, int)>().having((s) => s.$2, '列数', 1).having((s) => s.$1, '顺序', byName));
  });

  testWidgets('鼠标操作的平台、窗口很宽：节点排成多列铺满；主页的出口 IP、「测速」「全部代理组」都和节点的右边对齐', (tester) async {
    await pump(tester, const Size(1318, 780), connected: true);
    // 多列的右边（列表左右各留 14）
    final right = tester.getRect(find.byType(GridView)).right - 14;
    expect(right, greaterThan(1200));
    expect(tester.getRect(find.byKey(const ValueKey('proxies-all-groups'))).right, closeTo(right, 14));
    expect(tester.getRect(find.byKey(const ValueKey('home-strip'))).right, closeTo(right, 14));
  }, variant: TargetPlatformVariant.desktop());
}
