import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_group_picker.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'desktop_home_rig.dart';

/// 用 [rig] 的替身搭一个页面，内容是 [home]：外面放哪一种主框架由测试定。
Widget hostOf(DesktopHomeRig rig, Widget home) => MultiBlocProvider(
  providers: [
    BlocProvider<VpnBloc>.value(value: rig.vpn),
    BlocProvider<ProfileCubit>.value(value: rig.profile),
    BlocProvider<SubscriptionItemCubit>.value(value: rig.subscription),
    BlocProvider<GroupCubit>.value(value: rig.group),
    BlocProvider<HomeProxiesCubit>.value(value: rig.proxies),
    BlocProvider<HomeConnectCubit>.value(value: rig.connect),
    BlocProvider<WindowsServiceCubit>.value(value: rig.windowsService),
  ],
  child: MaterialApp(
    theme: lightTheme,
    locale: const Locale('zh'),
    localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: S.supportedLocales,
    home: home,
  ),
);

/// 平板（触控、带侧栏的框架）上的主页。尺寸是侧栏以外的页面区。
void main() {
  late DesktopHomeRig rig;

  setUp(SettingsStorage.mockInit);

  const landscape = Size(1064, 752);
  const portrait = Size(584, 1232);
  const phoneLandscape = Size(644, 372);

  final nodes = find.byKey(const ValueKey('nodes-stub'));
  final subscription = find.byKey(const ValueKey('subscription-tile'));
  final group = find.byKey(const ValueKey('group-tile'));

  Future<void> pump(
    WidgetTester tester,
    Size size, {
    int profileId = 1,
    VpnState? state,
    double textScale = 1,
    bool realNodes = false,
    bool nested = false,
    SubscriptionItemEntry? entry,
    int nodeCount = 12,
    List<int> profileIds = const [1],
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    rig = DesktopHomeRig(
      profileId: profileId,
      entry: entry,
      nested: nested,
      nodes: [for (var i = 0; i < nodeCount; i++) 'node-$i'],
    );
    addTearDown(rig.dispose);
    // 别的订阅和第一个同一份配置：默认代理组同名
    final entries = rig.subscription.state.items;
    for (final id in profileIds) {
      entries[id] = entries[1]!;
    }
    if (state != null) rig.vpn.push(state);
    var page = rig.page();
    if (realNodes) {
      final proxies = ProxiesCubit(
        vpnBloc: rig.vpn,
        profileCubit: rig.profile,
        subscriptionItemCubit: rig.subscription,
        groupCubit: rig.group,
      );
      addTearDown(proxies.close);
      page = BlocProvider<ProxiesCubit>.value(value: proxies, child: rig.page(stubNodes: false));
    }
    await tester.pumpWidget(page);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('横屏：左边状态、右边节点；没连接和已连接是同一个版式', (tester) async {
    await pump(tester, landscape);
    final idle = (tester.getRect(subscription), tester.getRect(nodes));
    expect(idle.$2.left, greaterThan(idle.$1.right));
    expect(idle.$2.right, greaterThan(landscape.width - 20));
    expect(idle.$2.height, greaterThan(600));
    rig.vpn.push(connectedState());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getRect(subscription), idle.$1);
    expect(tester.getRect(nodes), idle.$2);
    // 节点已经铺开：不再有要点开的那一行；出站模式还在
    expect(group, findsNothing);
    expect(find.byType(ClashModeSwitch), findsOneWidget);
  });

  testWidgets('7 寸横屏：状态那一栏不比手机的一列窄，节点仍排两列', (tester) async {
    await pump(tester, const Size(744, 552), realNodes: true);
    expect(tester.getRect(subscription).width, greaterThanOrEqualTo(332));
    final first = tester.getRect(find.byType(ProxyTile).at(0)), second = tester.getRect(find.byType(ProxyTile).at(1));
    expect(second.top, first.top);
    expect(first.left, greaterThan(tester.getRect(subscription).right));
  });

  testWidgets('竖屏：一列，节点在状态下面，用满剩下的高度', (tester) async {
    for (final state in [null, connectedState()]) {
      await pump(tester, portrait, state: state);
      final sub = tester.getRect(subscription), list = tester.getRect(nodes);
      expect(list.top, greaterThan(sub.bottom));
      expect(list.bottom, portrait.height);
      expect(list.height, greaterThan(600));
      expect(group, findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('转屏：节点列表是同一份，不重新建', (tester) async {
    await pump(tester, landscape);
    final before = tester.element(nodes);
    tester.view.physicalSize = portrait;
    await tester.pump();
    expect(identical(tester.element(nodes), before), isTrue);
  });

  // 真节点列表的滚动位置
  ScrollPosition nodesPosition(WidgetTester tester) => tester
      .state<ScrollableState>(find.ancestor(of: find.byType(ProxyTile).first, matching: find.byType(Scrollable)).first)
      .position;

  testWidgets('页面区变窄、节点列表撤掉再回来：滚动位置不丢', (tester) async {
    await pump(tester, const Size(1064, 552), realNodes: true, nodeCount: 80);
    nodesPosition(tester).jumpTo(300);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(640, 552);
    await tester.pumpAndSettle();
    expect(find.byType(ProxyTile), findsNothing);
    tester.view.physicalSize = const Size(1064, 552);
    await tester.pumpAndSettle();
    expect(nodesPosition(tester).pixels, 300);
  });

  testWidgets('换订阅：代理组同名，节点列表也从头看起；换回来位置还在', (tester) async {
    for (final size in [landscape, portrait]) {
      await pump(tester, size, realNodes: true, nodeCount: 120, profileIds: [1, 2]);
      nodesPosition(tester).jumpTo(300);
      await tester.pumpAndSettle();
      rig.profile.emit(rig.profile.state.copyWith(profileId: 2));
      await tester.pumpAndSettle();
      expect(nodesPosition(tester).pixels, 0, reason: '第二个订阅的列表没有从头看起');
      rig.profile.emit(rig.profile.state.copyWith(profileId: 1));
      await tester.pumpAndSettle();
      expect(nodesPosition(tester).pixels, 300, reason: '换回第一个订阅，位置丢了');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('换成直连再换回规则模式：节点列表的滚动位置不丢', (tester) async {
    await pump(tester, landscape, state: connectedState(), realNodes: true, nodeCount: 120);
    nodesPosition(tester).jumpTo(300);
    await tester.pumpAndSettle();
    rig.vpn.push(
      VpnState(
        proxyState: const ProxyStarted(),
        clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: 'Direct'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ProxyTile), findsNothing);
    rig.vpn.push(connectedState());
    await tester.pumpAndSettle();
    expect(nodesPosition(tester).pixels, 300);
  });

  testWidgets('别的页弹出键盘：主页的版式不变，节点列表还是同一份', (tester) async {
    for (final (size, keyboard) in [(landscape, 300.0), (portrait, 600.0)]) {
      await pump(tester, size);
      final before = tester.element(nodes), rect = tester.getRect(nodes);
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pump();
      expect(nodes, findsOneWidget, reason: '弹出键盘以后节点列表没了');
      expect(identical(tester.element(nodes), before), isTrue);
      expect(tester.getRect(nodes), rect);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetViewInsets();
    }
  });

  testWidgets('别的页弹出键盘：真的节点列表也不跟着变矮', (tester) async {
    await pump(tester, landscape, realNodes: true, nodeCount: 80);
    nodesPosition(tester).jumpTo(300);
    await tester.pumpAndSettle();
    final height = nodesPosition(tester).viewportDimension;
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(nodesPosition(tester).pixels, 300);
    expect(nodesPosition(tester).viewportDimension, height);
  });

  testWidgets('别的页弹出键盘：没有订阅的空状态、横过来的手机都不动', (tester) async {
    final add = find.byKey(const ValueKey('home-add-subscription'));
    for (final (size, profileId, target) in [(landscape, 0, add), (portrait, 0, add), (phoneLandscape, 1, subscription)]) {
      await pump(tester, size, profileId: profileId);
      final rect = tester.getRect(target);
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      await tester.pumpAndSettle();
      expect(tester.getRect(target), rect);
      await tester.pumpWidget(const SizedBox());
      tester.view.resetViewInsets();
    }
  });

  testWidgets('一整页的滚动位置不带到两栏的状态那一栏', (tester) async {
    await pump(tester, const Size(744, 372), state: connectedState(), textScale: 2.5);
    ScrollPosition around() => tester
        .state<ScrollableState>(find.ancestor(of: subscription, matching: find.byType(Scrollable)).first)
        .position;
    around().jumpTo(20);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(744, 480);
    await tester.pumpAndSettle();
    expect(nodes, findsOneWidget);
    expect(around().maxScrollExtent, greaterThan(20));
    expect(around().pixels, 0);
    tester.view.physicalSize = const Size(744, 372);
    await tester.pumpAndSettle();
    expect(around().pixels, 20);
  });

  // 手机转屏，主页是一整页滚动
  late ValueNotifier<bool> sidebar;

  Future<void> pumpPhone(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 420);
    addTearDown(tester.view.reset);
    rig = DesktopHomeRig(nodes: [for (var i = 0; i < 12; i++) 'node-$i']);
    addTearDown(rig.dispose);
    rig.vpn.push(connectedState());
    sidebar = ValueNotifier(false);
    addTearDown(sidebar.dispose);
    final page = GlobalKey();
    await tester.pumpWidget(
      hostOf(
        rig,
        ValueListenableBuilder<bool>(
          valueListenable: sidebar,
          builder: (context, on, _) {
            final child = HomePageMobile(key: page);
            return on ? DesktopShellScope(child: child) : MobileShellScope(child: child);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> rotate(WidgetTester tester, {required bool landscape}) async {
    sidebar.value = landscape;
    tester.view.physicalSize = landscape ? const Size(644, 300) : const Size(390, 420);
    await tester.pumpAndSettle();
  }

  ScrollPosition page(WidgetTester tester) => tester
      .state<ScrollableState>(find.ancestor(of: subscription, matching: find.byType(Scrollable)).first)
      .position;

  // 状态那一段自己的滚动位置
  ScrollPosition statusPosition(WidgetTester tester) => tester
      .state<ScrollableState>(
        find.ancestor(of: find.byKey(const ValueKey('home-pane-status')), matching: find.byType(Scrollable)).first,
      )
      .position;

  testWidgets('状态那一段滚下去，换成一整页再换回两栏：位置还在', (tester) async {
    await pump(tester, const Size(744, 480), state: connectedState(), textScale: 2.5);
    expect(statusPosition(tester).maxScrollExtent, greaterThan(20));
    statusPosition(tester).jumpTo(20);
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(744, 372);
    await tester.pumpAndSettle();
    expect(nodes, findsNothing, reason: '前提：换成了一整页');
    // 一整页的滚动位置是另一份
    expect(page(tester).pixels, 0);
    tester.view.physicalSize = const Size(744, 480);
    await tester.pumpAndSettle();
    expect(statusPosition(tester).pixels, 20, reason: '换回两栏以后，状态那一段的滚动位置丢了');
  });

  testWidgets('状态那一段滚下去，换成上下两段再换回两栏：位置还在', (tester) async {
    await pump(tester, const Size(744, 480), state: connectedState(), textScale: 2.5);
    expect(statusPosition(tester).maxScrollExtent, greaterThan(20));
    statusPosition(tester).jumpTo(20);
    await tester.pumpAndSettle();
    // 竖着的那一种放得下整段，没有可滚的
    tester.view.physicalSize = const Size(744, 1750);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getRect(nodes).top, greaterThan(tester.getRect(subscription).bottom), reason: '前提：上下两段');
    expect(statusPosition(tester).pixels, statusPosition(tester).maxScrollExtent);
    tester.view.physicalSize = const Size(744, 480);
    await tester.pumpAndSettle();
    expect(statusPosition(tester).pixels, 20, reason: '换回两栏以后，状态那一段的滚动位置丢了');
  });

  testWidgets('竖屏转横屏、再转回来：滚动位置不丢', (tester) async {
    await pumpPhone(tester);
    expect(page(tester).maxScrollExtent, greaterThan(60));
    page(tester).jumpTo(60);
    await tester.pumpAndSettle();
    await rotate(tester, landscape: true);
    expect(nodes, findsNothing);
    expect(page(tester).maxScrollExtent, greaterThan(60));
    expect(page(tester).pixels, 60, reason: '转到横屏以后滚动位置丢了');
    await rotate(tester, landscape: false);
    expect(page(tester).pixels, 60, reason: '转回竖屏以后滚动位置丢了');
  });

  testWidgets('代理组开合过、里面的列表滚过：不影响页面自己的滚动位置', (tester) async {
    await pumpPhone(tester);
    page(tester).jumpTo(60);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('group-tile')));
    await tester.pumpAndSettle();
    final list = tester
        .state<ScrollableState>(
          find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(Scrollable)).first,
        )
        .position;
    expect(list.pixels, 0);
    expect(list.maxScrollExtent, greaterThan(20));
    list.jumpTo(20);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('group-tile')));
    await tester.pumpAndSettle();
    expect(page(tester).pixels, 60);
    await rotate(tester, landscape: true);
    expect(page(tester).pixels, 60, reason: '转屏以后滚动位置丢了');
  });

  testWidgets('横过来的手机（很矮）：仍是一列，代理组点开才展开；内容最宽 640', (tester) async {
    await pump(tester, phoneLandscape, state: connectedState());
    expect(nodes, findsNothing);
    expect(group, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await pump(tester, const Size(900, 372), state: connectedState());
    expect(nodes, findsNothing);
    expect(tester.getRect(subscription).right, lessThanOrEqualTo(640));
  });

  testWidgets('竖屏、字号放得很大：状态那一段放不下时回到一整页滚动，不溢出', (tester) async {
    await pump(tester, portrait, state: connectedState(), textScale: 2);
    expect(tester.takeException(), isNull);
    expect(nodes, findsNothing);
  });

  testWidgets('还没有订阅：整页只有「添加订阅」，没有空的节点栏', (tester) async {
    for (final size in [landscape, portrait]) {
      await pump(tester, size, profileId: 0);
      expect(nodes, findsNothing);
      final add = tester.getRect(find.byKey(const ValueKey('home-add-subscription')));
      expect(add.center.dx, moreOrLessEquals(size.width / 2, epsilon: 1));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('直连：不列节点，写一句不经过节点', (tester) async {
    await pump(
      tester,
      landscape,
      state: VpnState(
        proxyState: const ProxyStarted(),
        clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: 'Direct'),
      ),
    );
    expect(nodes, findsNothing);
    expect(find.byKey(const ValueKey('home-direct-note')), findsOneWidget);
    expect(find.byType(ClashModeSwitch), findsOneWidget);
  });

  testWidgets('没连接也列出订阅里的节点，排成几列；上面写代理组的名字和节点数', (tester) async {
    await pump(tester, landscape, realNodes: true);
    expect(find.byType(ProxyTile), findsNWidgets(12));
    final first = tester.getRect(find.byType(ProxyTile).at(0)), second = tester.getRect(find.byType(ProxyTile).at(1));
    expect(second.top, first.top);
    expect(second.left, greaterThan(first.right));
    // 左右两栏的第一块拼块上边对齐
    expect(first.top, moreOrLessEquals(tester.getRect(subscription).top, epsilon: 0.5));
    final header = find.byKey(const ValueKey('proxies-embedded-group'));
    expect(find.descendant(of: header, matching: find.text('proxy')), findsOneWidget);
    expect(find.descendant(of: header, matching: find.textContaining('12')), findsOneWidget);
  });

  testWidgets('默认出站是单个节点：节点那一栏列第一个代理组，不写「连接后才能看到节点」', (tester) async {
    final names = [for (var i = 0; i < 12; i++) 'node-$i'];
    await pump(
      tester,
      landscape,
      realNodes: true,
      entry: SubscriptionItemEntry(
        singBox: homeFixture(nodes: names, routeFinal: 'node-3'),
        syncStatus: SyncStatus.success,
      ),
    );
    expect(find.byType(ProxyTile), findsNWidgets(12));
    expect(find.text('连接后才能看到节点'), findsNothing);
  });

  testWidgets('订阅的配置还没读出来：节点那一栏先空着，不写「连接后才能看到节点」', (tester) async {
    await pump(tester, landscape, realNodes: true, entry: SubscriptionItemEntry(syncStatus: SyncStatus.loading, isLoading: true));
    expect(find.text('暂无节点'), findsNothing);
    expect(find.text('连接后才能看到节点'), findsNothing);
    expect(subscription, findsOneWidget);
  });

  const unreadable = '文件读不了';
  final unreadableNote = find.byKey(const ValueKey('home-nodes-unreadable'));
  final directState = VpnState(
    proxyState: const ProxyStarted(),
    clashMode: ClientClashMode(modes: const ['Rule', 'Direct', 'Global'], currentMode: 'Direct'),
  );

  testWidgets('订阅的配置文件读不出来：两种版式的节点那一栏都写明文件读不了', (tester) async {
    for (final size in [landscape, portrait]) {
      await pump(tester, size, realNodes: true, entry: const SubscriptionItemEntry(syncStatus: SyncStatus.error));
      expect(find.text(unreadable), findsOneWidget, reason: '节点那一栏空着，没有写原因');
      expect(find.descendant(of: unreadableNote, matching: find.text(unreadable)), findsOneWidget);
      expect(find.byType(ProxyTile), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('订阅的配置文件读不出来：还在读：先空着', (tester) async {
    for (final (entry, ids) in [
      (const SubscriptionItemEntry(isLoading: true), [1]),
      // 记录还没有
      (null, [1, 2]),
    ]) {
      await pump(tester, landscape, realNodes: true, entry: entry, profileIds: ids);
      if (ids.length > 1) {
        rig.subscription.state.items.remove(2);
        rig.profile.emit(rig.profile.state.copyWith(profileId: 2));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }
      expect(subscription, findsOneWidget);
      expect(find.text(unreadable), findsNothing);
      expect(find.text('暂无节点'), findsNothing);
      expect(find.byType(ProxyTile), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('订阅的配置文件读不出来：更新失败、上一次的配置还在：照常列节点', (tester) async {
    await pump(
      tester,
      landscape,
      realNodes: true,
      entry: SubscriptionItemEntry(
        singBox: homeFixture(nodes: [for (var i = 0; i < 12; i++) 'node-$i']),
        syncStatus: SyncStatus.error,
      ),
    );
    expect(find.byType(ProxyTile), findsNWidgets(12));
    expect(find.text(unreadable), findsNothing);
  });

  testWidgets('订阅的配置文件读不出来：直连时仍写不经过节点', (tester) async {
    await pump(tester, landscape, state: directState, entry: const SubscriptionItemEntry(syncStatus: SyncStatus.error));
    expect(find.byKey(const ValueKey('home-direct-note')), findsOneWidget);
    expect(find.text(unreadable), findsNothing);
  });

  testWidgets('配置里没有代理组：节点那一栏写「暂无节点」', (tester) async {
    await pump(
      tester,
      landscape,
      realNodes: true,
      entry: SubscriptionItemEntry(
        singBox: SingBox.fromJson({
          'dns': <String, dynamic>{},
          'inbounds': <dynamic>[],
          'route': <String, dynamic>{},
          'outbounds': <dynamic>[],
        }),
        syncStatus: SyncStatus.success,
      ),
    );
    expect(find.text('连接后才能看到节点'), findsNothing);
    expect(find.text('暂无节点'), findsOneWidget);
  });

  testWidgets('节点那一栏整组测速没有结果：「当前节点」也写「超时」', (tester) async {
    addTearDown(() => latencyVerdicts.useScope(Object()));
    await pump(tester, landscape, state: connectedState());
    rig.vpn.push(
      connectedState().copyWith(
        groups: rig.group.state.groups,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('node-on')), findsOneWidget);
    expect(find.text('超时'), findsNothing);
    latencyVerdicts.markTested('proxy', now: DateTime.now().subtract(const Duration(minutes: 1)));
    await tester.pump();
    expect(find.text('超时'), findsOneWidget);
    latencyVerdicts.useScope(Object());
    await tester.pumpWidget(const SizedBox());
  });

  // 再次测速：上一次按时间估的「超时」在这一刻撤下
  // 主页的测速键记在 '@home/组' 名下，节点列表的「测速」记在组自己名下
  const homeKey = '@home/proxy', groupKey = 'proxy';
  final homeTest = find.byKey(const ValueKey('test-tile'));
  final listTest = find.byKey(const ValueKey('proxies-test'));

  void settled(String key) =>
      latencyVerdicts.markTested(key, now: DateTime.now().subtract(const Duration(minutes: 1)));
  bool stands(String key) => latencyVerdicts.timedOut(key, urlTestTime: 0);

  Future<void> endTest(WidgetTester tester) async {
    latencyVerdicts.useScope(Object());
    // 图标摆一下、数字变淡的那段时间走完
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  }

  /// 已连接、内核报了代理组，没有测速记录。
  Future<void> connectWithGroups(WidgetTester tester) async {
    addTearDown(() => latencyVerdicts.useScope(Object()));
    rig.vpn.push(connectedState().copyWith(groups: rig.group.state.groups));
    await tester.pumpAndSettle();
  }

  /// 单独的一页 [child]，外面是手机的框架，[sidebar] 为真时是带侧栏的框架。
  Future<void> pumpIn(WidgetTester tester, Widget child, {required bool sidebar}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = sidebar ? landscape : const Size(390, 800);
    addTearDown(tester.view.reset);
    rig = DesktopHomeRig(nodes: [for (var i = 0; i < 12; i++) 'node-$i']);
    addTearDown(rig.dispose);
    final proxies = ProxiesCubit(
      vpnBloc: rig.vpn,
      profileCubit: rig.profile,
      subscriptionItemCubit: rig.subscription,
      groupCubit: rig.group,
    );
    addTearDown(proxies.close);
    await tester.pumpWidget(
      BlocProvider<ProxiesCubit>.value(
        value: proxies,
        child: hostOf(rig, sidebar ? DesktopShellScope(child: child) : MobileShellScope(child: child)),
      ),
    );
    await connectWithGroups(tester);
  }

  testWidgets('再次测速撤下上一次的「超时」：主页测出来的，在旁边的节点列表再测', (tester) async {
    await pump(tester, landscape, realNodes: true, state: connectedState());
    await connectWithGroups(tester);
    settled(homeKey);
    // 别的代理组的不受影响
    settled('@home/other');
    settled('other');
    await tester.pump();
    expect(find.text('超时'), findsOneWidget, reason: '前提：上一次测速写了「超时」');
    await tester.tap(listTest);
    await tester.pump();
    expect(find.text('超时'), findsNothing, reason: '节点列表再次测速，「当前节点」还写着上一次的「超时」');
    expect(stands('@home/other'), isTrue);
    expect(stands('other'), isTrue);
    await endTest(tester);
  });

  testWidgets('再次测速撤下上一次的「超时」：节点列表测出来的，在一整页的版式里用主页的测速键再测', (tester) async {
    await pump(tester, phoneLandscape, state: connectedState());
    await connectWithGroups(tester);
    settled(groupKey);
    settled('@home/other');
    settled('other');
    await tester.pump();
    expect(find.text('超时'), findsOneWidget, reason: '前提：上一次测速写了「超时」');
    await tester.ensureVisible(homeTest);
    await tester.pumpAndSettle();
    await tester.tap(homeTest);
    await tester.pump();
    expect(find.text('超时'), findsNothing, reason: '主页再次测速，「当前节点」还写着上一次的「超时」');
    expect(stands('@home/other'), isTrue);
    expect(stands('other'), isTrue);
    await endTest(tester);
  });

  testWidgets('再次测速撤下上一次的「超时」：默认组里选中的是另一个组，两个入口都撤得干净', (tester) async {
    // 「当前节点」看的两份：主页测速键记在里面那个组名下，节点列表记在默认组名下
    const inner = '@home/inner';
    await pump(tester, landscape, realNodes: true, nested: true, state: connectedState());
    await connectWithGroups(tester);
    settled(inner);
    await tester.pump();
    expect(find.text('超时'), findsOneWidget, reason: '前提：上一次测速写了「超时」');
    await tester.tap(listTest);
    await tester.pump();
    expect(find.text('超时'), findsNothing, reason: '在节点列表再测');
    await endTest(tester);

    await pump(tester, phoneLandscape, nested: true, state: connectedState());
    await connectWithGroups(tester);
    settled(groupKey);
    await tester.pump();
    expect(find.text('超时'), findsOneWidget, reason: '前提：上一次测速写了「超时」');
    await tester.ensureVisible(homeTest);
    await tester.pumpAndSettle();
    await tester.tap(homeTest);
    await tester.pump();
    expect(find.text('超时'), findsNothing, reason: '在主页再测');
    await endTest(tester);
  });

  testWidgets('再次测速撤下上一次的「超时」：带侧栏的框架里，节点页的「测速」和快捷键都撤下主页那一份', (tester) async {
    await pumpIn(tester, const ProxiesPageMobile(), sidebar: true);
    for (final (name, test) in <(String, Future<void> Function())>[
      ('测速', () => tester.tap(listTest)),
      ('快捷键', () async => proxiesTestRequest.value++),
    ]) {
      settled(homeKey);
      settled(groupKey);
      expect(stands(homeKey) && stands(groupKey), isTrue, reason: '前提：两份都到点了');
      await test();
      await tester.pump();
      expect(stands(groupKey), isFalse, reason: name);
      expect(stands(homeKey), isFalse, reason: '$name：主页那一份没有撤下');
    }
    await endTest(tester);
  });

  testWidgets('再次测速撤下上一次的「超时」：手机竖屏：两处各撤各的', (tester) async {
    await pumpIn(tester, const HomePageMobile(), sidebar: false);
    settled(homeKey);
    settled(groupKey);
    await tester.ensureVisible(homeTest);
    await tester.pumpAndSettle();
    await tester.tap(homeTest);
    await tester.pump();
    expect(stands(homeKey), isFalse);
    expect(stands(groupKey), isTrue, reason: '主页测速撤下了节点列表那一份');
    await endTest(tester);

    await pumpIn(tester, const ProxiesPageMobile(), sidebar: false);
    settled(homeKey);
    settled(groupKey);
    await tester.tap(listTest);
    await tester.pump();
    expect(stands(groupKey), isFalse);
    expect(stands(homeKey), isTrue, reason: '节点页测速撤下了主页那一份');
    await endTest(tester);
  });

  testWidgets('再次测速撤下上一次的「超时」：鼠标操作的平台：节点列表测速只撤下自己那一份', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpIn(tester, const ProxiesPageMobile(), sidebar: true);
      settled(homeKey);
      settled(groupKey);
      proxiesTestRequest.value++;
      await tester.pump();
      expect(stands(groupKey), isFalse);
      expect(stands(homeKey), isTrue, reason: '鼠标操作的平台上撤下了主页那一份');
      await endTest(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('按 Tab：先走完左边一栏，再到节点那一栏，不来回跳', (tester) async {
    await pump(tester, landscape, realNodes: true, state: connectedState());
    final split = tester.getRect(subscription).right;
    final sides = <bool>[];
    for (var i = 0; i < 14; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus?.context;
      if (focused == null) continue;
      final box = focused.findRenderObject();
      if (box is! RenderBox) continue;
      sides.add(box.localToGlobal(Offset.zero).dx > split);
    }
    expect(sides, contains(true));
    expect(sides, contains(false));
    final firstRight = sides.indexOf(true);
    expect(sides.skip(firstRight), everyElement(isTrue), reason: '$sides');
  });

  // 键盘焦点放到 [target] 里面那一块可以点的上
  Future<void> focusIn(WidgetTester tester, Finder target) async {
    final inside = find.descendant(of: target, matching: find.byType(Text)).first;
    Focus.of(tester.element(inside)).requestFocus();
    await tester.pump();
    final focused = FocusManager.instance.primaryFocus!.context!;
    expect(
      find.descendant(of: target, matching: find.byElementPredicate((e) => e == focused)),
      findsOneWidget,
      reason: '前提：焦点在 $target 里面',
    );
  }

  Future<void> pressKey(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  for (final (name, size) in [('两栏', landscape), ('上下两段', portrait)]) {
    testWidgets('翻页键：焦点在节点列表上面的测速上，滚节点列表，状态那一段不动（$name）', (tester) async {
      await pump(tester, size, realNodes: true, nodeCount: 80);
      await focusIn(tester, listTest);
      await pressKey(tester, LogicalKeyboardKey.pageDown);
      expect(tester.takeException(), isNull);
      expect(nodesPosition(tester).pixels, greaterThan(100), reason: '节点列表没有滚动');
      expect(statusPosition(tester).pixels, 0);
      await pressKey(tester, LogicalKeyboardKey.pageUp);
      expect(tester.takeException(), isNull);
      expect(nodesPosition(tester).pixels, 0);
    });
  }

  testWidgets('翻页键：焦点在状态那一段里面，滚的是那一段；手指也拖得动', (tester) async {
    await pump(tester, const Size(744, 480), state: connectedState(), textScale: 2.5, realNodes: true, nodeCount: 80);
    expect(statusPosition(tester).maxScrollExtent, greaterThan(20), reason: '前提：状态那一段放不下');
    await focusIn(tester, subscription);
    await pressKey(tester, LogicalKeyboardKey.pageDown);
    expect(tester.takeException(), isNull);
    expect(statusPosition(tester).pixels, greaterThan(20));
    expect(nodesPosition(tester).pixels, 0);
    await pressKey(tester, LogicalKeyboardKey.pageUp);
    expect(statusPosition(tester).pixels, 0);
    await tester.drag(subscription, const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(statusPosition(tester).pixels, greaterThan(20), reason: '手指拖不动状态那一段');
  });

  testWidgets('翻页键：竖屏、焦点在状态那一段里面，不抛异常', (tester) async {
    await pump(tester, portrait, realNodes: true, nodeCount: 80);
    await focusIn(tester, subscription);
    await pressKey(tester, LogicalKeyboardKey.pageDown);
    expect(tester.takeException(), isNull);
    expect(nodesPosition(tester).pixels, 0);
  });

  testWidgets('翻页键：没有节点、只写一句说明时不起作用，也不抛异常', (tester) async {
    const unreadableEntry = SubscriptionItemEntry(syncStatus: SyncStatus.error);
    for (final (size, state, entry, note) in [
      for (final size in [landscape, portrait]) ...[
        (size, directState, null, const ValueKey('home-direct-note')),
        (size, connectedState(), unreadableEntry, const ValueKey('home-nodes-unreadable')),
      ],
    ]) {
      await pump(tester, size, realNodes: true, state: state, entry: entry);
      expect(find.byKey(note), findsOneWidget);
      final before = statusPosition(tester).pixels;
      // 没有点过任何东西：焦点不在哪一个滚动区里面
      expect(Scrollable.maybeOf(FocusManager.instance.primaryFocus!.context!), isNull);
      for (final key in [LogicalKeyboardKey.pageDown, LogicalKeyboardKey.pageUp]) {
        await pressKey(tester, key);
        expect(tester.takeException(), isNull);
        expect(statusPosition(tester).pixels, before);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('翻页键：一整页的版式，焦点在页面里面时滚这一页，不在时不抛异常', (tester) async {
    await pump(tester, phoneLandscape, state: connectedState());
    expect(page(tester).maxScrollExtent, greaterThan(20), reason: '前提：一屏放不下');
    await pressKey(tester, LogicalKeyboardKey.pageDown);
    expect(tester.takeException(), isNull);
    await focusIn(tester, subscription);
    page(tester).jumpTo(0);
    await tester.pump();
    await pressKey(tester, LogicalKeyboardKey.pageDown);
    expect(tester.takeException(), isNull);
    expect(page(tester).pixels, greaterThan(20));
  });

  testWidgets('翻页键：换列数、换单列、换代理组以后，仍滚节点列表', (tester) async {
    final names = [for (var i = 0; i < 80; i++) 'node-$i'];
    await pump(
      tester,
      landscape,
      realNodes: true,
      nodeCount: 80,
      entry: SubscriptionItemEntry(singBox: homeFixture(nested: true, nodes: names), syncStatus: SyncStatus.success),
    );
    Future<void> check(String step) async {
      nodesPosition(tester).jumpTo(0);
      await tester.pump();
      await focusIn(tester, listTest);
      await pressKey(tester, LogicalKeyboardKey.pageDown);
      expect(tester.takeException(), isNull, reason: step);
      expect(nodesPosition(tester).pixels, greaterThan(100), reason: '$step：节点列表没有滚动');
    }

    int columns() {
      final top = tester.getTopLeft(find.byType(ProxyTile).first).dy;
      return find.byType(ProxyTile).evaluate().where((e) => (e.renderObject! as RenderBox).localToGlobal(Offset.zero).dy == top).length;
    }

    final header = find.byKey(const ValueKey('proxies-embedded-group'));
    nodesPosition(tester).jumpTo(0);
    await tester.pump();
    final before = columns();
    tester.view.physicalSize = const Size(1900, 1000);
    await tester.pumpAndSettle();
    expect(columns(), greaterThan(before), reason: '前提：列数变了');
    await check('换列数');

    SettingsStorage().proxiesViewMode = 1;
    rig.vpn.push(connectedState());
    await tester.pumpAndSettle();
    nodesPosition(tester).jumpTo(0);
    await tester.pump();
    expect(columns(), 1, reason: '前提：换成了单列');
    await check('换单列');

    expect(find.descendant(of: header, matching: find.text('proxy')), findsOneWidget);
    rig.subscription.state.items[1] = SubscriptionItemEntry(
      singBox: homeFixture(nested: true, nodes: names, routeFinal: 'inner'),
      syncStatus: SyncStatus.success,
    );
    rig.vpn.push(const VpnState());
    // 只走一帧：新的列表还在淡入时按也一样
    await tester.pump();
    await tester.pump();
    expect(find.descendant(of: header, matching: find.text('inner')), findsOneWidget, reason: '前提：换了代理组');
    await check('换代理组');
  });

  testWidgets('默认组里全是代理组：写一共几项，不写「节点 · 0 个」', (tester) async {
    await pump(
      tester,
      landscape,
      realNodes: true,
      entry: SubscriptionItemEntry(
        singBox: SingBox.fromJson({
          'dns': <String, dynamic>{},
          'inbounds': <dynamic>[],
          'route': <String, dynamic>{},
          'outbounds': [
            {
              'type': 'selector',
              'tag': 'proxy',
              'outbounds': ['group-a', 'group-b'],
            },
            for (final g in ['group-a', 'group-b'])
              {
                'type': 'urltest',
                'tag': g,
                'outbounds': ['node-0'],
              },
            {'type': 'socks', 'tag': 'node-0', 'server': '192.0.2.1', 'server_port': 1},
          ],
        }),
        syncStatus: SyncStatus.success,
      ),
    );
    expect(find.byType(ProxyTile), findsNWidgets(2));
    expect(find.text('节点 · 0 个'), findsNothing);
    expect(find.text('代理组 · 共 2 项'), findsOneWidget);
  });

  testWidgets('鼠标操作的平台不走这个版式', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pump(tester, landscape);
      expect(find.byKey(const ValueKey('home-pane-status')), findsNothing);
      await tester.pumpWidget(const SizedBox());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  test('哪种大小用哪种版式', () {
    expect(homeShellLayoutOf(landscape), HomeShellLayout.split);
    // 7 寸平板横屏
    expect(homeShellLayoutOf(const Size(744, 552)), HomeShellLayout.split);
    expect(homeShellLayoutOf(portrait), HomeShellLayout.stacked);
    expect(homeShellLayoutOf(const Size(808, 1318)), HomeShellLayout.stacked);
    expect(homeShellLayoutOf(phoneLandscape), HomeShellLayout.page);
    expect(homeShellLayoutOf(const Size(900, 420)), HomeShellLayout.page);
    expect(homeShellLayoutOf(const Size(584, 600)), HomeShellLayout.page);
    expect(homeShellLayoutOf(portrait, textScale: 2), HomeShellLayout.page);
  });
}
