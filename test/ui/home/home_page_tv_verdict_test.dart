import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/ui/main/tv/main_page_tv.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_mode_helper.dart';
import '../proxies/proxies_page_tv_shell_rig.dart';

/// 电视主屏节点行的「超时」：跟着测速结论变，只属于「这一次连接 + 这个订阅」。
/// 主屏和节点页一起放在壳里：两页说的归属要一样，不会互相清掉对方的结论。
void main() {
  setUp(() {
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
    latencyVerdicts.useScope(Object());
  });

  final groups = [
    tvGroup('proxy', ['node-a', 'node-b'], delays: {'node-b': 50}),
  ];
  late PushVpnBloc vpn;
  late ProfileCubit profile;
  late PushGroupCubit group;
  late PushProxiesCubit proxies;
  late GoRouter router;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);
    vpn = PushVpnBloc(true);
    addTearDown(vpn.close);
    profile = ProfileCubit(vpnBloc: vpn, initialProfileId: 1);
    addTearDown(profile.close);
    group = PushGroupCubit(groups);
    addTearDown(group.close);
    proxies = PushProxiesCubit(groups);
    addTearDown(proxies.close);
    final items = SubscriptionItemCubit();
    addTearDown(items.close);
    router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (c, s, shell) => MainPageTv(navigationShell: shell),
          branches: [
            StatefulShellBranch(routes: [GoRoute(path: '/', builder: (c, s) => const HomePage())]),
            StatefulShellBranch(routes: [GoRoute(path: '/proxies', builder: (c, s) => const ProxiesPage())]),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MultiBlocProvider(
      providers: [
        BlocProvider<VpnBloc>.value(value: vpn),
        BlocProvider<ProfileCubit>.value(value: profile),
        BlocProvider<SubscriptionItemCubit>.value(value: items),
        BlocProvider<GroupCubit>.value(value: group),
        BlocProvider<ProxiesCubit>.value(value: proxies),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
      ),
    ));
    await settle(tester);
  }

  bool timeoutOn(String key) => find
      .descendant(of: find.byKey(ValueKey(key)), matching: find.textContaining('Timeout', findRichText: true))
      .evaluate()
      .isNotEmpty;
  bool timedOut() => timeoutOn('tv-home-node');

  testWidgets('主屏显示着时结论变化：节点行跟着变，主屏不整页重建', (tester) async {
    await pumpApp(tester);
    expect(timedOut(), isFalse);
    final home = tester.widget(find.descendant(of: find.byType(HomePage), matching: find.byType(Scaffold)).first);

    latencyVerdicts.markNodeFailed('node-a');
    await settle(tester);
    expect(timedOut(), isTrue, reason: '测不通以后节点行应写「超时」');
    latencyVerdicts.clearNodes(['node-a']);
    await settle(tester);
    expect(timedOut(), isFalse, reason: '结论撤下以后节点行不该还写「超时」');
    expect(
      identical(tester.widget(find.descendant(of: find.byType(HomePage), matching: find.byType(Scaffold)).first), home),
      isTrue,
    );
    latencyVerdicts.useScope(Object());
  });

  testWidgets('断开再连上、换订阅：同名的节点不带着上一次的「超时」', (tester) async {
    await pumpApp(tester);
    Future<void> fail() async {
      latencyVerdicts.markNodeFailed('node-a');
      // 推一次新的分组：节点行重建一次
      group.push([tvGroup('proxy', ['node-a', 'node-b'])]);
      await settle(tester);
      expect(timedOut(), isTrue, reason: '前提：测不通的节点写「超时」');
    }

    await fail();
    vpn.push(const VpnState(proxyState: ProxyStopped()));
    group.push(const []);
    await settle(tester);
    vpn.push(const VpnState(proxyState: ProxyStarted()));
    group.push(groups);
    await settle(tester);
    expect(timedOut(), isFalse, reason: '重新连上以后节点行不该还写「超时」');

    await fail();
    // ignore: invalid_use_of_visible_for_testing_member
    profile.emit(profile.state.copyWith(profileId: 2));
    await settle(tester);
    expect(timedOut(), isFalse, reason: '换订阅以后节点行不该还写「超时」');
    latencyVerdicts.useScope(Object());
  });

  for (final (name, path, key) in const [
    ('主屏', '/', 'tv-home-node'),
    ('节点页', '/proxies', 'tv-proxy-card-node-a'),
  ]) {
    testWidgets('$name显示着，两次绘制之间断开又连上：不带着上一次的「超时」', (tester) async {
      await pumpApp(tester);
      router.go(path);
      await settle(tester);
      latencyVerdicts.markNodeFailed('node-a');
      await settle(tester);
      expect(timeoutOn(key), isTrue, reason: '前提：测不通的节点写「超时」');

      // 中间不绘制：build 只看得到前后都是已连接
      vpn.push(const VpnState(proxyState: ProxyStopped()));
      await tester.idle();
      vpn.push(const VpnState(proxyState: ProxyStarted()));
      await settle(tester);
      expect(timeoutOn(key), isFalse);
      latencyVerdicts.useScope(Object());
    });
  }

  testWidgets('主屏和节点页轮流重建：不清掉对方的结论', (tester) async {
    await pumpApp(tester);
    router.go('/proxies');
    await settle(tester);
    latencyVerdicts.markNodeFailed('node-a');
    await settle(tester);
    expect(timeoutOn('tv-proxy-card-node-a'), isTrue);

    router.go('/');
    await settle(tester);
    proxies.push([tvGroup('proxy', ['node-a', 'node-b'])]);
    group.push([tvGroup('proxy', ['node-a', 'node-b'])]);
    await settle(tester);
    expect(timedOut(), isTrue);
    router.go('/proxies');
    await settle(tester);
    expect(timeoutOn('tv-proxy-card-node-a'), isTrue);
    latencyVerdicts.useScope(Object());
  });

  testWidgets('主屏拆掉以后结论再变：不报错', (tester) async {
    await pumpApp(tester);
    await tester.pumpWidget(const SizedBox());
    latencyVerdicts.markNodeFailed('node-a');
    await tester.pump();
    expect(tester.takeException(), isNull);
    latencyVerdicts.useScope(Object());
  });
}
