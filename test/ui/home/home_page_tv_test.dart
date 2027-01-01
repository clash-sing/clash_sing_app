import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:clash_sing_app/src/ui/widgets/mobile/new_day.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/ui/home/tv/home_page_tv.dart' show tvHomeShowsFailure;
import 'package:clash_sing_app/src/ui/home/tv/tv_intro.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/wash_background.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/background_and_back.dart';
import '../../helpers/tv_grow_helper.dart';
import '../../helpers/tv_min_font.dart';
import '../../helpers/tv_mode_helper.dart';

/// HomePage 的 TV 分支测试：主屏是电源键加右边几行入口（节点、订阅、设置）。
/// 1. 未启动状态显示电源键和「按确认键连接」，焦点默认在电源键上；
/// 2. 正在启停时电源键仍能拿着焦点（只是不响应），焦点不会丢；
/// 3. 右边各行按确认键打开对应的子页；没有订阅时第一行是「添加订阅」；
/// 4. 连接后节点行写当前用的节点和它所在的组。
///
/// subscriptionItemVMProvider 刻意不 override——测试环境无 MMKV，provider
/// 会 AsyncError，这正是要验证的容忍路径（订阅摘要渲染占位而非抛错）。
void main() {
  setUp(() {
    // 订阅摘要占位路径：SubscriptionItemCubit 读不到仓库时落错误条目渲染
    // '--'（容忍路径），存储仍 mock 防真实 MMKV 访问
    SettingsStorage.mockInit();
    CsSettingsStorage.mockInit();
    CoreStorage.mockInit();
  });
  /// 强制 isTv=true 渲染 TV 形态（视口取 TV 尺度 1280x720）
  /// [permissionChecker] / [singBox] 不传即走真实实现；传入假实现用于断言
  /// 「先检查权限、再启动内核」的调用顺序。
  late _StatefulFakeVpnBloc vpn;
  late ProfileCubit profile;
  // 测试里没有色调表：AppTone.of 取浅色、未连接的那一组
  final tone = AppTone.resolve(Brightness.light, connected: false);

  Future<GoRouter> pumpHome(
    WidgetTester tester, {
    required ProxyState proxyState,
    VpnErrorKind? failure,
    int profileId = 1,
    GroupState groups = const GroupState(),
    bool withSubscriptionData = false,
    Future<bool> Function(BuildContext)? permissionChecker,
    Future<bool> Function(BuildContext)? localNetworkChecker,
    FlutterSingBox? singBox,
    Size size = const Size(1280, 720),
    int warmFrames = 5,
    bool disableAnimations = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final bloc = _StatefulFakeVpnBloc(
      VpnState(proxyState: proxyState, failure: failure),
      singBox: singBox ?? _NoopSingBox(),
    );
    bloc.add(const VpnInitRequested());
    vpn = bloc;
    addTearDown(bloc.close);

    final profileCubit = ProfileCubit(vpnBloc: bloc, initialProfileId: profileId);
    profile = profileCubit;
    addTearDown(profileCubit.close);
    final subscriptionItemCubit = withSubscriptionData ? _LoadedItems(profileId) : SubscriptionItemCubit();
    addTearDown(subscriptionItemCubit.close);
    final groupCubit = _FixedGroupCubit(
      groups,
      vpnBloc: bloc,
      profileCubit: profileCubit,
      subscriptionItemCubit: subscriptionItemCubit,
    );
    addTearDown(groupCubit.close);

    final originalChecker = notificationPermissionChecker;
    if (permissionChecker != null) {
      notificationPermissionChecker = permissionChecker;
    }
    addTearDown(() => notificationPermissionChecker = originalChecker);
    final originalLocalNetworkChecker = localNetworkPermissionChecker;
    if (localNetworkChecker != null) {
      localNetworkPermissionChecker = localNetworkChecker;
    }
    addTearDown(
      () => localNetworkPermissionChecker = originalLocalNetworkChecker,
    );

    // 路由结构和 App 里一样：主屏和各子页是壳里的分支（外面包焦点管理），「用手机添加订阅」页是压在
    // 整个壳上面的顶层页面。子页只写自己的路径，用来断言打开了哪一页
    Widget page(String path) => Scaffold(body: Text('page:$path'));
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (c, s, shell) => TvFocusScope(activeKey: shell.currentIndex, child: shell),
          branches: [
            StatefulShellBranch(routes: [GoRoute(path: '/', builder: (c, s) => const HomePage())]),
            for (final path in ['/proxies', '/subs', '/settings'])
              StatefulShellBranch(routes: [GoRoute(path: path, builder: (c, s) => page(path))]),
          ],
        ),
        GoRoute(path: '/tv-web-import', builder: (c, s) => page('/tv-web-import')),
      ],
    );

    await tester.pumpWidget(
      MultiBlocProvider(
          providers: [
            BlocProvider<VpnBloc>.value(value: bloc),
            BlocProvider<ProfileCubit>.value(value: profileCubit),
            BlocProvider<SubscriptionItemCubit>.value(
              value: subscriptionItemCubit,
            ),
            BlocProvider<GroupCubit>.value(value: groupCubit),
          ],
          child: MaterialApp.router(
            builder: disableAnimations
                ? (context, child) => MediaQuery(
                      data: MediaQuery.of(context).copyWith(disableAnimations: true),
                      child: child!,
                    )
                : null,
            routerConfig: router,
            localizationsDelegates: S.localizationsDelegates,
            supportedLocales: S.supportedLocales,
          ),
        ),
    );
    // 推几帧让首焦落下（连接动效还在进行时 pumpAndSettle 会等它走完）
    for (var i = 0; i < warmFrames; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    return router;
  }

  /// 某个元素自己的焦点节点：电源键的 key 挂在可聚焦区域里面；各行的 key 挂在整行上，
  /// 取行里面那块底的焦点
  /// 被上层页面盖住的主屏也能找到（[skipOffstage] 为 false）。
  FocusNode nodeOf(WidgetTester tester, Key key, {bool skipOffstage = true}) {
    final self = find.byKey(key, skipOffstage: skipOffstage);
    final inner = find.descendant(of: self, matching: find.byType(TvSurface), skipOffstage: skipOffstage);
    return Focus.of(tester.element(inner.evaluate().isEmpty ? self : inner.first));
  }

  bool hasFocus(WidgetTester tester, Key key) => nodeOf(tester, key).hasFocus;

  Future<void> pressOk(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  String location(GoRouter router) => router.routerDelegate.currentConfiguration.uri.toString();

  testWidgets('电视待机过了一夜再打开：到期天数跟着少一天', (tester) async {
    var now = DateTime(2030, 12, 29, 22);
    NewDayBuilder.clock = () => now;
    addTearDown(() => NewDayBuilder.clock = DateTime.now);
    await pumpHome(tester, proxyState: const ProxyStopped(), withSubscriptionData: true);
    int days() => tester.widget<SubscriptionReadout>(find.byType(SubscriptionReadout)).summary!.days;
    expect(days(), 3);
    await backgroundAndBack(tester, () => now = DateTime(2030, 12, 30, 8));
    expect(days(), 2);
  });

  testWidgets('未启动状态：电源键加「按确认键连接」，焦点默认在电源键上', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStopped());

    expect(find.byKey(const ValueKey('tv-power-button')), findsOneWidget);
    // 测试环境默认英文 locale，文案断言与 en arb 一致；电视上没有「点击」
    expect(find.text('Press OK to connect'), findsOneWidget);
    expect(find.text('Tap to Connect'), findsNothing);
    expect(hasFocus(tester, const ValueKey('tv-power-button')), isTrue);
    // 订阅摘要容忍 provider AsyncError：渲染占位而非抛错（容忍路径真实执行）
    expect(find.text('--'), findsOneWidget);
  });

  testWidgets('节点名带「|」：画面上只写前半段，读屏读到完整的名字', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHome(
      tester,
      proxyState: const ProxyStarted(),
      groups: GroupState(
        defaultGroup: 'proxy',
        groups: [
          ClientGroup(
            tag: 'proxy',
            type: 'selector',
            selectable: true,
            selected: 'node-a | 0.5x',
            isExpand: true,
            items: [ClientGroupItem(tag: 'node-a | 0.5x', type: 'vmess', urlTestTime: 1, urlTestDelay: 88)],
          ),
        ],
      ),
    );

    final row = find.byKey(const ValueKey('tv-home-node'));
    expect(find.descendant(of: row, matching: find.text('node-a')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'node-a, 0\.5x')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('主屏露在外面、有电源键时才算写得出失败原因：换到子页、被顶层页面盖住、没有订阅、主屏拆掉都不算', (tester) async {
    final router = await pumpHome(tester, proxyState: const ProxyStopped());
    expect(tvHomeShowsFailure.value, isTrue);
    router.go('/subs');
    await tester.pumpAndSettle();
    expect(tvHomeShowsFailure.value, isFalse, reason: '在订阅页');
    router.go('/');
    await tester.pumpAndSettle();
    expect(tvHomeShowsFailure.value, isTrue);
    unawaited(router.push('/tv-web-import'));
    await tester.pumpAndSettle();
    expect(tvHomeShowsFailure.value, isFalse, reason: '被顶层页面盖住');
    router.pop();
    await tester.pumpAndSettle();
    expect(tvHomeShowsFailure.value, isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(tvHomeShowsFailure.value, isFalse, reason: '主屏拆掉了');

    await pumpHome(tester, proxyState: const ProxyStopped(), profileId: 0);
    expect(tvHomeShowsFailure.value, isFalse, reason: '没有订阅：没有电源键');
  });

  testWidgets('连接失败：电源键下面写上一次为什么没连上、按确认键重试（一直留着，不只弹一下）', (tester) async {
    for (final (failure, text) in [
      (VpnErrorKind.ruleSetDownload, 'Rules not loaded. Press OK to retry'),
      (VpnErrorKind.permissionDenied, 'VPN not allowed. Press OK, then choose OK in the system prompt'),
      (VpnErrorKind.other, 'Press OK to retry'),
    ]) {
      await pumpHome(tester, proxyState: const ProxyStopped(), failure: failure);
      expect(find.text(text), findsOneWidget, reason: '$failure');
      expect(find.text('Press OK to connect'), findsNothing);
      expect(hasFocus(tester, const ValueKey('tv-power-button')), isTrue);
    }
  });

  testWidgets('焦点不在电源键上时不写「按确认键…」（这时按确认键打开的是别的）；失败原因照常留着', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarted());
    expect(find.text('Press OK to disconnect'), findsOneWidget);
    final hintBox = tester.getRect(find.text('Press OK to disconnect'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('Press OK to disconnect'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text('Press OK to disconnect'), findsOneWidget);
    expect(tester.getRect(find.text('Press OK to disconnect')), hintBox, reason: '提示这一行的位置不跟着变');

    // 屏幕窄一点时「Press OK to disconnect」刚好折成两行：留的高度要和真画出来的一样
    for (final width in [880.0, 900.0, 905.0]) {
      await pumpHome(tester, proxyState: const ProxyStarted(), size: Size(width, 720));
      final box = tester.getRect(find.byKey(const ValueKey('tv-power-button')));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(tester.getRect(find.byKey(const ValueKey('tv-power-button'))), box, reason: '宽 $width');
    }

    // 焦点在电源键上时提示是两行、移走后只剩一行：电源键不跟着上下跳
    await pumpHome(tester, proxyState: const ProxyStopped(), failure: VpnErrorKind.permissionDenied);
    final powerBox = tester.getRect(find.byKey(const ValueKey('tv-power-button')));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('VPN not allowed'), findsOneWidget);
    expect(tester.getRect(find.byKey(const ValueKey('tv-power-button'))), powerBox);

    for (final (failure, focused, unfocused) in [
      (VpnErrorKind.ruleSetDownload, 'Rules not loaded. Press OK to retry', 'Rules not loaded'),
      // 原因不明：状态词已经写了「连接失败」，提示这一行空着，不重复
      (VpnErrorKind.other, 'Press OK to retry', 'Connection failed'),
    ]) {
      await pumpHome(tester, proxyState: const ProxyStopped(), failure: failure);
      expect(find.text(focused), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(find.text(focused), findsNothing);
      expect(find.text(unfocused), findsOneWidget);
    }
  });

  testWidgets('正在连接：电源键仍拿着焦点，焦点不丢；没有一直转的圈（弱的电视盒子上每帧都要重画）', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarting());

    expect(hasFocus(tester, const ValueKey('tv-power-button')), isTrue);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    // 连接中的那一圈停住不动：等得到静止
    await tester.pumpAndSettle();
  });

  testWidgets('未连接时节点行写「连接后才能换节点」（节点页没连接时也列出节点，只是不能换）', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStopped());

    expect(find.byKey(const ValueKey('tv-home-node')), findsOneWidget);
    expect(find.text('Connect to switch proxies'), findsOneWidget);
  });

  testWidgets('已连接、分组还没到：节点行写「请稍候」，不写「连接后才能换节点」', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarted());

    expect(find.text('Connect to switch proxies'), findsNothing);
    final row = find.byKey(const ValueKey('tv-home-node'));
    expect(find.descendant(of: row, matching: find.text('Please wait...')), findsOneWidget);
  });

  testWidgets('连接后节点行写当前用的节点和它所在的组', (tester) async {
    await pumpHome(
      tester,
      proxyState: const ProxyStarted(),
      groups: GroupState(
        defaultGroup: 'proxy',
        groups: [
          ClientGroup(
            tag: 'proxy',
            type: 'selector',
            selectable: true,
            selected: 'node-a',
            isExpand: true,
            items: [ClientGroupItem(tag: 'node-a', type: 'vmess', urlTestTime: 1, urlTestDelay: 88)],
          ),
        ],
      ),
    );

    final row = find.byKey(const ValueKey('tv-home-node'));
    expect(find.descendant(of: row, matching: find.text('node-a')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('proxy')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.textContaining('88', findRichText: true)), findsOneWidget);
  });

  testWidgets('画出来的字都不小于电视上最小的字号（节点的延迟、订阅的流量和到期都有）', (tester) async {
    await pumpHome(
      tester,
      proxyState: const ProxyStarted(),
      withSubscriptionData: true,
      size: const Size(960, 540),
      groups: GroupState(
        defaultGroup: 'proxy',
        groups: [
          ClientGroup(
            tag: 'proxy',
            type: 'selector',
            selectable: true,
            selected: 'node-a',
            isExpand: true,
            items: [ClientGroupItem(tag: 'node-a', type: 'vmess', urlTestTime: 1, urlTestDelay: 88)],
          ),
        ],
      ),
    );
    expect(find.byType(SubscriptionReadout), findsOneWidget);
    expectTvFontSizes(tester);
  });

  testWidgets('从电源键按右键：落在右边第一行（节点；没有订阅时是添加订阅），按左键回电源键', (tester) async {
    for (final (profileId, first) in [(1, 'tv-home-node'), (0, 'tv-home-add-sub')]) {
      // 订阅读数在的时候订阅行更高，右边一列的中心落在订阅行上：按几何找最近的会落错行
      await pumpHome(tester, proxyState: const ProxyStopped(), profileId: profileId, withSubscriptionData: true);
      if (profileId == 0) {
        // 没有订阅时电源键不能聚焦：从设置行往上、往左都回不到它，这里只看右边第一行
        expect(hasFocus(tester, ValueKey(first)), isTrue);
        continue;
      }
      expect(hasFocus(tester, const ValueKey('tv-power-button')), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(hasFocus(tester, ValueKey(first)), isTrue, reason: '右键应落在 $first');
      // 从第二行按左键也回电源键
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(hasFocus(tester, const ValueKey('tv-power-button')), isTrue);
    }
  });

  testWidgets('左上角是标志和应用名（和手机主页的页头一样）：只能看，焦点到不了', (tester) async {
    for (final profileId in [1, 0]) {
      await pumpHome(tester, proxyState: const ProxyStopped(), profileId: profileId);

      final brand = find.byKey(const ValueKey('tv-home-brand'));
      expect(find.descendant(of: brand, matching: find.text('Clash Sing')), findsOneWidget);
      final logo = tester.widget<SvgPicture>(find.descendant(of: brand, matching: find.byType(SvgPicture)));
      // 颜色取当时的色调：选中深蓝（也是主页标志的颜色）
      expect(logo.colorFilter, ColorFilter.mode(tone.sel, BlendMode.srcIn));
      // 标志 36、名字 24：名字比子页的标题（26）小一档，不比行标题（18）还小太多
      expect(tester.getSize(find.descendant(of: brand, matching: find.byType(SvgPicture))), const Size(36, 36));
      expect(tester.widget<Text>(find.descendant(of: brand, matching: find.text('Clash Sing'))).style!.fontSize, 24);
      // 在左上角：比右边的各行和电源键都高，靠左
      final rect = tester.getRect(brand);
      // 安全区：离屏幕左边 48、上边 27（Android TV 设计指南的 5%）
      expect(rect.left, 48);
      expect(rect.top, 27);
      final first = profileId > 0 ? 'tv-home-node' : 'tv-home-add-sub';
      expect(rect.bottom, lessThanOrEqualTo(tester.getRect(find.byKey(ValueKey(first))).top));
      expect(rect.left, lessThan(200));
      // 里面没有能拿焦点的东西；从最上面一行往上按，焦点不离开这一行
      final focusable = find.descendant(of: brand, matching: find.byType(Focus));
      for (final e in focusable.evaluate()) {
        expect((e.widget as Focus).canRequestFocus, isFalse);
      }
      nodeOf(tester, ValueKey(first)).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(hasFocus(tester, ValueKey(first)), isTrue);
    }
  });

  testWidgets('右边是两组拼块：节点和订阅拼成一组，设置另成一组', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStopped(), withSubscriptionData: true);

    TvSurface surface(String key) =>
        tester.widget<TvSurface>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TvSurface)));
    Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));
    const big = Radius.circular(Tiles.outer);
    const small = Radius.circular(Tiles.inner);

    expect(surface('tv-home-node').radius,
        const BorderRadius.only(topLeft: big, topRight: big, bottomLeft: small, bottomRight: small));
    expect(surface('tv-home-sub').radius,
        const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: big));
    expect(surface('tv-home-settings').radius, const BorderRadius.all(big));
    expect(rect('tv-home-sub').top - rect('tv-home-node').bottom, moreOrLessEquals(Tiles.gap));
    expect(rect('tv-home-settings').top - rect('tv-home-sub').bottom, moreOrLessEquals(TvStyle.gap));
  });

  testWidgets('右边各行按确认键打开对应的子页', (tester) async {
    for (final (key, path) in [
      ('tv-home-node', '/proxies'),
      ('tv-home-sub', '/subs'),
      ('tv-home-settings', '/settings'),
    ]) {
      final router = await pumpHome(tester, proxyState: const ProxyStopped());
      nodeOf(tester, ValueKey(key)).requestFocus();
      await tester.pump();
      await pressOk(tester);
      expect(location(router), path, reason: '$key 应打开 $path');
      expect(find.text('page:$path'), findsOneWidget);
    }
  });

  testWidgets('没有订阅：左边是大号的灰色标志和「还没有订阅」，没有电源键；第一行是「添加订阅」并拿着焦点，按确认键打开「用手机添加订阅」页', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStopped(), profileId: 0);

    expect(find.byKey(const ValueKey('tv-home-sub')), findsNothing);
    expect(find.byKey(const ValueKey('tv-power-button')), findsNothing);
    final logo = tester.widget<SvgPicture>(find.byKey(const ValueKey('tv-home-empty-logo')));
    expect(logo.colorFilter, ColorFilter.mode(tone.mut, BlendMode.srcIn));
    expect(tester.getSize(find.byKey(const ValueKey('tv-home-empty-logo'))).width, greaterThanOrEqualTo(96));
    expect(find.text('No subscriptions yet'), findsOneWidget);
    expect(hasFocus(tester, const ValueKey('tv-home-add-sub')), isTrue);
    // 下面一行说怎么加（用手机），不写「Web 导入」这种说法
    final add = find.byKey(const ValueKey('tv-home-add-sub'));
    expect(find.descendant(of: add, matching: find.text('Scan with your phone to add')), findsOneWidget);

    await pressOk(tester);
    // 「用手机添加订阅」页是压在主屏上面的页面（按返回键回主屏），看页面而不是看地址
    expect(find.text('page:/tv-web-import'), findsOneWidget);
  });

  testWidgets('加了第一个订阅、从「用手机添加订阅」页回到主屏：焦点在电源键上，按确认键就能连接', (tester) async {
    final calls = <String>[];
    final router = await pumpHome(
      tester,
      proxyState: const ProxyStopped(),
      profileId: 0,
      singBox: _RecordingSingBox(calls),
    );
    await pressOk(tester);
    // 等「用手机添加订阅」页完全盖住主屏（用户要用手机扫码、提交，成功总在这之后）
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('page:/tv-web-import'), findsOneWidget);

    // 导入成功：当前订阅变成新加的这个。「用手机添加订阅」页还要停几秒显示成功，再自己退回主屏
    // ignore: invalid_use_of_visible_for_testing_member
    profile.emit(profile.state.copyWith(profileId: 1));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // 主屏还被盖着：焦点不能交给看不见的电源键，这时按确认键不能在后台连接
    expect(nodeOf(tester, const ValueKey('tv-power-button'), skipOffstage: false).hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(calls, isNot(contains('startVpn')));

    router.pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(hasFocus(tester, const ValueKey('tv-power-button')), isTrue);
  });

  testWidgets('订阅删光了、内核还没停下：仍然放电源键，能按它断开（和手机一样）', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarted(), profileId: 0);

    expect(find.byKey(const ValueKey('tv-home-empty-logo')), findsNothing);
    expect(nodeOf(tester, const ValueKey('tv-power-button')).canRequestFocus, isTrue);
    expect(find.byKey(const ValueKey('tv-home-add-sub')), findsOneWidget);
  });

  testWidgets('连接的那一下：主屏底下铺着和手机同一种底色，从电源键的中心铺开', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarting());

    final wash = tester.widget<WashBackground>(find.byType(WashBackground));
    expect(wash.phase, ConnectionPhase.connecting);
    // 停住的那一圈不压到下面的状态词
    final center = tester.getCenter(find.byKey(const ValueKey('tv-power-button')));
    expect(tester.getRect(find.text('Connecting')).top, greaterThanOrEqualTo(center.dy + wash.halo));
    // 连接中停住的那一小圈要比电源键大，才不会整个藏在电源键下面
    final power = tester.getRect(find.byKey(const ValueKey('tv-power-button')));
    expect(wash.halo, greaterThan(power.width / 2 + 10));
    // origin 是电源键中心离右边、下边的距离
    final box = tester.getRect(find.byType(WashBackground));
    expect(wash.origin.dx, moreOrLessEquals(box.right - power.center.dx, epsilon: 0.5));
    expect(wash.origin.dy, moreOrLessEquals(box.bottom - power.center.dy, epsilon: 0.5));
  });

  testWidgets('连接、连上、断开的整个过程：焦点一直在电源键上，底色跟着走', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStopped());
    const power = ValueKey('tv-power-button');
    expect(hasFocus(tester, power), isTrue);

    for (final (state, phase) in [
      (const ProxyStarting(), ConnectionPhase.connecting),
      (const ProxyStarted(), ConnectionPhase.connected),
      (const ProxyStopping(), ConnectionPhase.disconnecting),
      (const ProxyStopped(), ConnectionPhase.idle),
    ]) {
      vpn.push(VpnState(proxyState: state));
      // 铺开最长 620 毫秒；多推几帧走完
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(tester.widget<WashBackground>(find.byType(WashBackground)).phase, phase);
      expect(hasFocus(tester, power), isTrue, reason: '$state 时焦点应还在电源键上');
    }
  });

  testWidgets('已连接：电源键不带模糊的光晕（弱的电视盒子上逐帧重画模糊很费）', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarted());

    expect(tester.widget<WashBackground>(find.byType(WashBackground)).phase, ConnectionPhase.connected);
    final disc = tester.widget<DecoratedBox>(find.byKey(const ValueKey('tv-power-button')));
    expect((disc.decoration as BoxDecoration).boxShadow ?? const [], isEmpty);
  });

  testWidgets('直连时写「直连中」，电源键的读屏名称也是；换回规则写「已连接」', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarted());
    final l10n = S.of(tester.element(find.byType(HomePage)));
    for (final (mode, text) in [(ClashMode.direct, l10n.connectedDirect), ('Rule', l10n.connected)]) {
      vpn.push(
        vpn.state.copyWith(
          clashMode: ClientClashMode(modes: const ['Rule', 'direct', 'global'], currentMode: mode),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(text), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel(text)), isSemantics(label: text, isToggled: true));
    }
  });

  testWidgets('直连时节点那一行写不经过节点，不写节点名；换回规则写节点名', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarted());
    final l10n = S.of(tester.element(find.byType(HomePage)));
    final row = find.byKey(const ValueKey('tv-home-node'));
    Finder inRow(String text) => find.descendant(of: row, matching: find.text(text));
    Future<void> mode(String mode) async {
      vpn.push(vpn.state.copyWith(clashMode: ClientClashMode(modes: const ['Rule', 'direct', 'global'], currentMode: mode)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await mode(ClashMode.direct);
    expect(inRow(l10n.directNoProxy), findsOneWidget);
    await mode('Rule');
    expect(inRow(l10n.directNoProxy), findsNothing);
  });

  testWidgets('运行中状态显示「已连接」且开关可停止', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarted());

    expect(find.byKey(const ValueKey('tv-power-button')), findsOneWidget);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets('按下电源键、连接前的检查还在走：马上写连接中；紧接着再按不重走，也不算取消', (tester) async {
    final gate = Completer<void>();
    var checks = 0;
    freshGate = () {
      checks++;
      return gate.future;
    };
    addTearDown(() => freshGate = ensureSubscriptionFresh);
    final calls = <String>[];
    await pumpHome(tester, proxyState: const ProxyStopped(), singBox: _RecordingSingBox(calls));
    await pressOk(tester);
    expect(find.text('Connecting'), findsOneWidget);
    expect(hasFocus(tester, const ValueKey('tv-power-button')), isTrue, reason: '焦点留在电源键上');
    await pressOk(tester);
    expect(checks, 1);
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 16));
    expect(calls, ['startVpn']);
  });

  testWidgets('连接前的检查还在走，过一会儿再按：取消，回到未连接，检查走完也不启动；焦点留在电源键上', (tester) async {
    var now = DateTime(2000);
    connectClock = () => now;
    addTearDown(() => connectClock = DateTime.now);
    final gate = Completer<void>();
    freshGate = () => gate.future;
    addTearDown(() => freshGate = ensureSubscriptionFresh);
    final calls = <String>[];
    await pumpHome(tester, proxyState: const ProxyStopped(), singBox: _RecordingSingBox(calls));
    await pressOk(tester);
    expect(find.text('Connecting'), findsOneWidget);
    now = now.add(const Duration(seconds: 1));
    await pressOk(tester);
    expect(find.text('Connecting'), findsNothing);
    expect(hasFocus(tester, const ValueKey('tv-power-button')), isTrue);
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(calls, isEmpty);
  });

  testWidgets('内核在启动时按确认键：发出停止请求；读屏名称是「取消连接」，能按', (tester) async {
    // 离前面几条发出的启动请求够远，不当成双击的第二下
    connectClock = () => DateTime(2100);
    addTearDown(() => connectClock = DateTime.now);
    final calls = <String>[];
    await pumpHome(tester, proxyState: const ProxyStarting(), singBox: _RecordingSingBox(calls));
    expect(
      tester.getSemantics(find.bySemanticsLabel('Cancel connection')),
      isSemantics(label: 'Cancel connection', isEnabled: true, isToggled: true),
    );
    await pressOk(tester);
    expect(calls, ['stopVpn']);
  });

  testWidgets('停止态激活开关：先请求通知权限，再启动内核', (tester) async {
    // 断言的是调用顺序——「先检查、后启动」正是 TV 与手机端对齐的那一点
    final calls = <String>[];
    await pumpHome(
      tester,
      proxyState: const ProxyStopped(),
      permissionChecker: (context) async {
        calls.add('check');
        return true;
      },
      singBox: _RecordingSingBox(calls),
    );

    await tester.tap(find.byKey(const ValueKey('tv-power-button')));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(calls, ['check', 'startVpn']);
    // 假内核不会有反应：等「连接中」的上限过去，不把它留给下一条
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('权限被拒不阻断启动：检查返回 false 仍要 startVpn', (tester) async {
    // 与手机端一致，返回值是 best-effort——不把权限当作启动前置条件
    final calls = <String>[];
    await pumpHome(
      tester,
      proxyState: const ProxyStopped(),
      permissionChecker: (context) async {
        calls.add('check');
        return false;
      },
      singBox: _RecordingSingBox(calls),
    );

    await tester.tap(find.byKey(const ValueKey('tv-power-button')));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(calls, ['check', 'startVpn']);
    // 假内核不会有反应：等「连接中」的上限过去，不把它留给下一条
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('先请求通知权限、再请求本地网络权限，拒绝也启动内核', (tester) async {
    // 本地网络权限与通知权限同为 best-effort：先通知、后本地网络，两者都不阻断启动
    final calls = <String>[];
    await pumpHome(
      tester,
      proxyState: const ProxyStopped(),
      permissionChecker: (context) async {
        calls.add('notification');
        return true;
      },
      localNetworkChecker: (context) async {
        calls.add('localNetwork');
        return false;
      },
      singBox: _RecordingSingBox(calls),
    );

    await tester.tap(find.byKey(const ValueKey('tv-power-button')));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(calls, ['notification', 'localNetwork', 'startVpn']);
    // 假内核不会有反应：等「连接中」的上限过去，不把它留给下一条
    await tester.pump(const Duration(seconds: 16));
  });

  testWidgets('右边各行末尾不放「›」：电视上它像「按右键」，按右键却不动；拿到焦点的样子已经说明能按', (tester) async {
    for (final profileId in [1, 0]) {
      await pumpHome(tester, proxyState: const ProxyStarted(), profileId: profileId, withSubscriptionData: true);
      expect(find.byIcon(CsIcons.chevronRight), findsNothing, reason: 'profileId $profileId');
    }
  });

  testWidgets('右边的行拿到焦点放大：整块都看得见，不被这一列的边切掉', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarted(), withSubscriptionData: true);
    for (final key in ['tv-home-node', 'tv-home-sub', 'tv-home-settings']) {
      nodeOf(tester, ValueKey(key)).requestFocus();
      await tester.pumpAndSettle();
      final row = find.byKey(ValueKey(key));
      expect(paintedRectOf(tester, row).width, greaterThan(tester.getSize(row).width), reason: key);
      expectNotClipped(tester, row);
      // 右边的行和左上角的品牌一样离屏幕边 48（放大时才伸进页边那一点）
      expect(tester.getRect(row).right, 1280 - 48, reason: key);
    }
  });

  testWidgets('主屏上按返回键：页面不拦，交给系统退出 App（连接不断）', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStarted());
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    // 遥控器的返回键先作为按键交给界面：主屏不处理它
    // （测试的按键模拟里 Android 的扫描码表没有这个键，借网页的键表发；只看逻辑键）
    final down = await tester.sendKeyDownEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.browserBack, platform: 'web');
    final up = await tester.sendKeyUpEvent(LogicalKeyboardKey.goBack, physicalKey: PhysicalKeyboardKey.browserBack, platform: 'web');
    expect(down, isFalse);
    expect(up, isFalse);
    // 没人处理的返回键由系统变成「返回」：主屏是最底下一层，交给系统退出 App
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(calls, contains('SystemNavigator.pop'));
    expect(vpn.state.proxyState, isA<ProxyStarted>());
  });

  group('冷启动的开场', () {
    tearDown(TvIntro.debugReset);

    Finder intro() => find.byKey(const ValueKey('tv-home-intro'));
    Finder introLogo() => find.byKey(const ValueKey('tv-home-intro-logo'));
    Finder brandLogo() =>
        find.descendant(of: find.byKey(const ValueKey('tv-home-brand')), matching: find.byType(SvgPicture));

    /// 开场那一层的底色
    Color backdrop(WidgetTester tester) =>
        tester.widget<ColoredBox>(find.descendant(of: intro(), matching: find.byType(ColoredBox)).first).color;

    /// 品牌位置的标志画不画出来（开场期间藏着，由开场的那只猫落到这里）
    bool brandShown(WidgetTester tester) =>
        tester.widget<SvgPicture>(brandLogo()).colorFilter == ColorFilter.mode(tone.sel, BlendMode.srcIn);

    testWidgets('接住系统启动画面：深蓝底、正中一只白猫；等系统把窗口淡入完（约 250 毫秒）才开始动，约 500 毫秒移到左上角，主屏同时露出来；不循环', (tester) async {
      TvIntro.arm(sdkInt: 33);
      await pumpHome(tester, proxyState: const ProxyStopped(), warmFrames: 0);

      // 第一帧：和系统启动画面一样
      expect(intro(), findsOneWidget);
      expect(backdrop(tester), TvIntro.splashBackground);
      final start = tester.getRect(introLogo());
      expect(start.center.dx, closeTo(640, 0.5));
      expect(start.center.dy, closeTo(360, 0.5));
      expect(start.width, closeTo(TvIntro.splashLogoFor(33), 0.5));
      expect(tester.widget<SvgPicture>(introLogo()).colorFilter, const ColorFilter.mode(TvIntro.splashLogo, BlendMode.srcIn));
      expect(brandShown(tester), isFalse);
      // 焦点一开始就在电源键上：开场期间按确认键照常连接
      expect(hasFocus(tester, const ValueKey('tv-power-button')), isTrue);
      // 品牌位置的标志不多套一层透明度（弱的电视盒子上每层都要单独合成）
      expect(find.ancestor(of: brandLogo(), matching: find.byType(Opacity)), findsNothing);

      // 系统还在把窗口淡入：停在第一帧的样子（这时就动，前一半在淡入里看不清）
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 240));
      expect(backdrop(tester), TvIntro.splashBackground);
      expect(tester.getRect(introLogo()), start);
      expect(TvIntro.delay, const Duration(milliseconds: 250));

      // 开始以后的一半：底色变淡、猫在半路上
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump(const Duration(milliseconds: 250));
      final alpha = backdrop(tester).a;
      expect(alpha, greaterThan(0));
      expect(alpha, lessThan(1));
      final mid = tester.getRect(introLogo());
      expect(mid.center.dx, lessThan(start.center.dx));
      expect(mid.width, lessThan(start.width));

      // 到位：开场那一层拿掉，品牌位置的标志露出来；之后没有动画在跑
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(intro(), findsNothing);
      expect(brandShown(tester), isTrue);
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('一个进程只放一次：主屏再建一次不放；没有冷启动（没有调用 arm）也不放', (tester) async {
      await pumpHome(tester, proxyState: const ProxyStopped(), warmFrames: 0);
      expect(intro(), findsNothing);

      TvIntro.arm(sdkInt: 33);
      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester, proxyState: const ProxyStopped(), warmFrames: 0);
      expect(intro(), findsOneWidget);
      await tester.pumpAndSettle();
      expect(intro(), findsNothing);
      // 换一棵树重建主屏
      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester, proxyState: const ProxyStopped(), warmFrames: 0);
      expect(intro(), findsNothing);
      expect(brandShown(tester), isTrue);
    });

    testWidgets('开场期间按确认键：照常连接（不用等开场放完）', (tester) async {
      final calls = <String>[];
      TvIntro.arm(sdkInt: 33);
      await pumpHome(
        tester,
        proxyState: const ProxyStopped(),
        warmFrames: 0,
        permissionChecker: (context) async => true,
        singBox: _RecordingSingBox(calls),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(intro(), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      expect(calls, contains('startVpn'));
      // 假内核不会有反应：等「连接中」的上限过去，不把它留给下一条
      await tester.pump(const Duration(seconds: 16));
    });

    testWidgets('系统关了动画：不放开场，主屏直接出来', (tester) async {
      TvIntro.arm(sdkInt: 33);
      await pumpHome(tester, proxyState: const ProxyStopped(), warmFrames: 0, disableAnimations: true);
      expect(intro(), findsNothing);
      expect(brandShown(tester), isTrue);
      // 也不留着等下一次
      expect(TvIntro.take(), isNull);
    });

    test('启动画面上猫的大小：Android 12 起系统按 288dp 画整张启动图标，之前的启动页是 96dp', () {
      // 启动图标单色层是 108 见方，标志图那一块正方形占其中 58.24
      expect(TvIntro.splashLogoFor(31), closeTo(288 * 58.24 / 108, 0.1));
      expect(TvIntro.splashLogoFor(33), closeTo(288 * 58.24 / 108, 0.1));
      expect(TvIntro.splashLogoFor(30), closeTo(96 * 58.24 / 108, 0.1));
      // 读不到系统版本时按新系统算（电视盒子新机多是 Android 12 以上）
      expect(TvIntro.splashLogoFor(null), TvIntro.splashLogoFor(31));
    });
  });


  for (final (state, failure, label, on, enabled) in const [
    (ProxyStopped(), null, 'Not connected', Tristate.isFalse, Tristate.isTrue),
    (ProxyStarting(), null, 'Cancel connection', Tristate.isTrue, Tristate.isTrue),
    (ProxyStarted(), null, 'Connected', Tristate.isTrue, Tristate.isTrue),
    (ProxyStopping(), null, 'Disconnecting', Tristate.isFalse, Tristate.isFalse),
    (ProxyStopped(), VpnErrorKind.configMissing, 'Connection failed', Tristate.isFalse, Tristate.isTrue),
  ]) {
    testWidgets('读屏：电源键是一颗开关，名称是现在的状态（连接中是点了做什么）（$label），和手机一样', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHome(tester, proxyState: state, failure: failure);
      final data = tester.getSemantics(find.byKey(const ValueKey('tv-power-button'))).getSemanticsData();
      expect(data.label, label);
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.flagsCollection.isToggled, on);
      expect(data.flagsCollection.isEnabled, enabled);
      // 遥控器的焦点还在它上面
      expect(data.flagsCollection.isFocused, Tristate.isTrue);
      expect(data.hasAction(SemanticsAction.tap), enabled == Tristate.isTrue);
      handle.dispose();
    });
  }

  testWidgets('没有订阅：两句说明各占一行，不在一句的中间折行', (tester) async {
    await pumpHome(tester, proxyState: const ProxyStopped(), profileId: 0);
    expect(find.text('Add a subscription to connect.\nYour provider gives you the subscription link.'), findsOneWidget);
  });
}

/// 不触碰平台通道的空插件替身：4 条流返回空流。
class _NoopSingBox extends FlutterSingBox {
  @override
  Stream<ProxyState> get proxyStateStream => const Stream.empty();

  @override
  Stream<ClientClashMode> get clashModeStream => const Stream.empty();

  @override
  Stream<List<ClientGroup>> get groupStream => const Stream.empty();

  @override
  Stream<ClientStatus> get connectedStatusStream => const Stream.empty();
}

/// 只记录调用、不触碰平台通道的插件替身。
///
/// 继承 [_NoopSingBox] 保证 VpnBloc 初始化时订阅流不会访问平台通道。
class _RecordingSingBox extends _NoopSingBox {
  _RecordingSingBox(this.calls);

  final List<String> calls;

  @override
  Future<void> startVpn() async => calls.add('startVpn');

  @override
  Future<void> stopVpn() async => calls.add('stopVpn');
}

/// 订阅读数已经加载好的 SubscriptionItemCubit 替身（剩余流量和到期两格都有数）
class _LoadedItems extends SubscriptionItemCubit {
  _LoadedItems(int profileId)
    : _fixed = SubscriptionItemsState(
        items: {
          profileId: SubscriptionItemEntry(
            profile: ProfileEntry(
              id: profileId,
              userOrder: profileId,
              name: '示例订阅',
              url: 'https://example.com/sub',
              lastUpdated: DateTime(2030),
              outboundsCount: 12,
              uploadBytes: 1 << 30,
              downloadBytes: 9 << 30,
              totalBytes: 100 << 30,
              expireAt: DateTime(2031).millisecondsSinceEpoch ~/ 1000,
            ),
            syncStatus: SyncStatus.success,
          ),
        },
      );

  final SubscriptionItemsState _fixed;

  @override
  SubscriptionItemsState get state => _fixed;

  @override
  Future<void> ensureLoaded(int profileId) async {}
}

/// 固定分组状态的 GroupCubit 替身：节点行读到的永远是 [_fixed]。
class _FixedGroupCubit extends GroupCubit {
  _FixedGroupCubit(this._fixed, {super.vpnBloc, super.profileCubit, super.subscriptionItemCubit});

  final GroupState _fixed;

  @override
  GroupState get state => _fixed;
}

/// 固定状态、真实处理命令事件的 VpnBloc 替身：UI 读到的永远是 [_state]，
/// 命令仍走真实处理链（因此 startVpn 调用可以被 _RecordingSingBox 记录）。
class _StatefulFakeVpnBloc extends VpnBloc {
  _StatefulFakeVpnBloc(this._state, {FlutterSingBox? singBox})
    : super(singBox: singBox ?? _NoopSingBox());

  VpnState _state;

  @override
  VpnState get state => _state;

  /// 换一个状态推给界面（模拟内核状态变化）
  void push(VpnState next) {
    _state = next;
    // ignore: invalid_use_of_visible_for_testing_member
    emit(next);
  }
}
