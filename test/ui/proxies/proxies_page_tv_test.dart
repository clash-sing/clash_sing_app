import 'dart:ui' show Tristate;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_grow_helper.dart';
import '../../helpers/noop_flutter_sing_box.dart';
import '../../helpers/tv_mode_helper.dart';
import '../../helpers/tv_min_font.dart';

/// ProxiesPage 的 TV 分支测试：壳接入 tvUI 后，TV 形态渲染
/// 左组列表（`tv-group-item-N`）与分组的节点网格（`tv-proxy-card-<tag>`）。
///
/// 打开节点页时，右边先显示当前实际在用的节点所在的组，焦点落在正在用的节点上：
/// 换节点只需要方向键挪过去按确认。测速在网格上方组名那一行；排序方式放在设置页里。
///
/// 方向键按行列号走、不按几何：从组按 → 进网格落在这一组正在用的节点上；网格里 ←→ 在一行里走、
/// ↑↓ 按列走；最上一行按 ↑ 到测速，测速按 ↓ 回到来的那个节点、按 ← 回组；最左一列按 ← 回组。
void main() {
  setUp(SettingsStorage.mockInit); // 注入 MemoryStorage,隔离 MMKV(页面读排序/视图设置)

  late ProfileCubit profile;
  late _FakeProxiesCubit proxies;

  /// 和 App 里一样的路由结构：主屏和节点页是壳里的两个分支，打开时在节点页
  GoRouter shellRouter() => GoRouter(
    initialLocation: '/proxies',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (c, s, shell) => TvFocusScope(activeKey: shell.currentIndex, child: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/', builder: (c, s) => Scaffold(body: TvCard(onActivate: () {}, child: const Text('home')))),
          ]),
          StatefulShellBranch(routes: [GoRoute(path: '/proxies', builder: (c, s) => const ProxiesPage())]),
        ],
      ),
    ],
  );

  /// [chain] 是 GroupCubit 给的选中链路（默认组一路选下去），最后一组是正在用的节点所在的组。
  /// [router] 不为 null 时按 App 里的路由结构放：主屏和节点页是壳里的两个分支，打开时在节点页
  Future<void> pumpProxies(
    WidgetTester tester, {
    ProxyState proxyState = const ProxyStarted(),
    List<String> chain = const ['-selector'],
    double textScale = 1,
    ProxiesState? state,
    GoRouter Function()? router,
  }) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(resetTvMode);
    await setTvMode(true);

    final vpnBloc = _FixedVpnBloc(VpnState(proxyState: proxyState));
    addTearDown(vpnBloc.close);
    final profileCubit = ProfileCubit(vpnBloc: vpnBloc, initialProfileId: 1);
    profile = profileCubit;
    addTearDown(profileCubit.close);


    final proxiesCubit = _FakeProxiesCubit();
    if (state != null) proxiesCubit.replace(state);
    proxies = proxiesCubit;
    addTearDown(proxiesCubit.close);
    final fixed = state ?? _buildState();
    final groupCubit = _FixedGroupCubit(GroupState(
      groups: [for (final tag in chain) fixed.groups.firstWhere((g) => g.tag == tag)],
    ));
    addTearDown(groupCubit.close);

    await tester.pumpWidget(MultiBlocProvider(
        providers: [
          BlocProvider<VpnBloc>.value(value: vpnBloc),
          BlocProvider<ProfileCubit>.value(value: profileCubit),
          BlocProvider<ProxiesCubit>.value(value: proxiesCubit),
          BlocProvider<GroupCubit>.value(value: groupCubit),
        ],
        child: router != null
            ? MaterialApp.router(
                routerConfig: router(),
                localizationsDelegates: S.localizationsDelegates,
                supportedLocales: S.supportedLocales,
              )
            : MaterialApp(
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
                  child: child!,
                ),
                // 和 App 里一样放在焦点管理下，才看得出默认焦点落在哪里
                home: const TvFocusScope(child: ProxiesPage()),
                localizationsDelegates: S.localizationsDelegates,
                supportedLocales: S.supportedLocales,
              ),
      ));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  FocusNode nodeOf(WidgetTester tester, String key) => Focus.of(
    tester.element(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TvSurface)).first),
  );

  bool cardHasFocus(WidgetTester tester, String key) => nodeOf(tester, key).hasFocus;

  testWidgets('渲染组列表与当前分组的节点', (tester) async {
    await pumpProxies(tester);

    expect(find.byKey(const ValueKey('tv-group-item-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-proxy-card-节点A')), findsOneWidget);
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('$scale 倍字号，节点名带「|」、一格有两行字：都不小于电视上最小的字号，不超出这一格', (tester) async {
      const names = ['示例节点 01 | 示例线路', '示例节点 02 | 0.5x'];
      await pumpProxies(
        tester,
        textScale: scale,
        state: ProxiesState(
          groups: [
            ClientGroup(
              tag: '-selector',
              type: 'selector',
              selectable: true,
              selected: names.first,
              isExpand: true,
              items: [for (final n in names) ClientGroupItem(tag: n, type: 'vmess', urlTestTime: 1, urlTestDelay: 88)],
            ),
          ],
        ),
      );
      expectTvFontSizes(tester);
      expect(tester.takeException(), isNull);
      for (final name in names) {
        final cell = tester.getRect(find.byKey(ValueKey('tv-proxy-card-$name')));
        final label = tester.getRect(find.descendant(of: find.byKey(ValueKey('tv-proxy-card-$name')), matching: find.byType(NodeLabel)));
        expect(label.top >= cell.top && label.bottom <= cell.bottom, isTrue, reason: '$label 超出 $cell');
      }
    });
  }

  testWidgets('打开时焦点落在正在用的节点上，不落在页头按钮或第一个节点上', (tester) async {
    await pumpProxies(tester);

    expect(cardHasFocus(tester, 'tv-proxy-card-节点B'), isTrue);
  });

  testWidgets('打开时右边显示正在用的节点所在的组（选中链路的最后一组）', (tester) async {
    await pumpProxies(tester, chain: ['-selector', '-other']);

    expect(find.byKey(const ValueKey('tv-proxy-card-节点C')), findsOneWidget);
    expect(cardHasFocus(tester, 'tv-proxy-card-节点C'), isTrue);
  });

  testWidgets('测速在网格上方组名那一行（写组名和项数），不在页头；没有排序', (tester) async {
    await pumpProxies(tester);

    final test = find.byKey(const ValueKey('tv-proxies-test'));
    expect(test, findsOneWidget);
    expect(find.descendant(of: find.byType(AppBar), matching: test), findsNothing);
    expect(find.byKey(const ValueKey('tv-proxies-sort')), findsNothing);
    // 和测速同一行写组名和项数；在网格上面
    final row = tester.getRect(test);
    final name = tester.getRect(find.byKey(const ValueKey('tv-proxies-group-name')));
    expect(tester.widget<Text>(find.byKey(const ValueKey('tv-proxies-group-name'))).data, '-selector');
    expect(find.text(' · 2 options'), findsOneWidget);
    expect((name.center.dy - row.center.dy).abs(), lessThan(4));
    expect(name.left, lessThan(row.left));
    expect(row.bottom, lessThanOrEqualTo(tester.getRect(find.byKey(const ValueKey('tv-proxy-card-节点A'))).top));
  });

  testWidgets('没连接时写明连接后才能换节点；测速拿不到焦点，打开时焦点在左边的组上', (tester) async {
    await pumpProxies(tester, proxyState: const ProxyStopped());

    final context = tester.element(find.byType(ProxiesPage));
    expect(find.text(S.of(context).nodesNotConnectedNote), findsOneWidget);
    expect(nodeOf(tester, 'tv-proxies-test').canRequestFocus, isFalse);
    expect(cardHasFocus(tester, 'tv-group-item-0'), isTrue);
  });

  testWidgets('正在用的节点在自动选节点的组里：打开时显示链路里最后一个能手动选的组', (tester) async {
    await pumpProxies(tester, chain: ['-selector', '-auto']);

    expect(find.byKey(const ValueKey('tv-proxy-card-节点B')), findsOneWidget);
    expect(cardHasFocus(tester, 'tv-proxy-card-节点B'), isTrue);
  });

  testWidgets('显示的是自动选节点的组：焦点落在左边这一组上，不落在测速上', (tester) async {
    await pumpProxies(tester, chain: ['-auto']);

    expect(find.byKey(const ValueKey('tv-proxy-card-节点D')), findsOneWidget);
    expect(cardHasFocus(tester, 'tv-group-item-2'), isTrue);
  });

  testWidgets('左边的组拿到焦点就切过去，不用再按确认键', (tester) async {
    await pumpProxies(tester);

    nodeOf(tester, 'tv-group-item-1').requestFocus();
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('tv-proxy-card-节点C')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-proxy-card-节点A')), findsNothing);
  });

  testWidgets('从最左一列的节点按左键：回到正在显示的那一组上，不跳到旁边的组', (tester) async {
    await pumpProxies(tester, chain: ['-other']);
    expect(cardHasFocus(tester, 'tv-proxy-card-节点C'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(cardHasFocus(tester, 'tv-group-item-1'), isTrue);
    expect(find.byKey(const ValueKey('tv-proxy-card-节点C')), findsOneWidget);
  });

  testWidgets('按确认键换节点：焦点留在刚选的节点上，不丢', (tester) async {
    await pumpProxies(tester);
    nodeOf(tester, 'tv-proxy-card-节点A').requestFocus();
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(cardHasFocus(tester, 'tv-proxy-card-节点A'), isTrue);
  });

  testWidgets('换了订阅以后再打开节点页：回到正在用的节点所在的组、焦点在正在用的节点上，不回到上次看的组', (tester) async {
    final router = shellRouter();
    await pumpProxies(tester, router: () => router);
    expect(cardHasFocus(tester, 'tv-proxy-card-节点B'), isTrue);

    // 看了看另一组，回主屏
    nodeOf(tester, 'tv-group-item-1').requestFocus();
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('tv-proxy-card-节点C')), findsOneWidget);
    router.go('/');
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    // 在别处换了订阅，再打开节点页
    // ignore: invalid_use_of_visible_for_testing_member
    profile.emit(profile.state.copyWith(profileId: 2));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    router.go('/proxies');
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(cardHasFocus(tester, 'tv-proxy-card-节点B'), isTrue);
  });

  testWidgets('换了订阅、新订阅里同名的组很长：再打开时滚到正在用的节点那一行，焦点在它上面', (tester) async {
    final router = shellRouter();
    await pumpProxies(tester, router: () => router);
    expect(cardHasFocus(tester, 'tv-proxy-card-节点B'), isTrue);
    router.go('/');
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    proxies.replace(_buildState(bigSelector: true));
    // ignore: invalid_use_of_visible_for_testing_member
    profile.emit(profile.state.copyWith(profileId: 2));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    router.go('/proxies');
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(cardHasFocus(tester, 'tv-proxy-card-n79'), isTrue);
  });

  testWidgets('节点页在前台时换了订阅：不重置，正看着的组不被换掉', (tester) async {
    final router = shellRouter();
    await pumpProxies(tester, router: () => router);
    nodeOf(tester, 'tv-group-item-1').requestFocus();
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('tv-proxy-card-节点C')), findsOneWidget);

    // ignore: invalid_use_of_visible_for_testing_member
    profile.emit(profile.state.copyWith(profileId: 2));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(find.byKey(const ValueKey('tv-proxy-card-节点C')), findsOneWidget);
    expect(cardHasFocus(tester, 'tv-group-item-1'), isTrue);
  });

  testWidgets('测速时延迟数字变淡：改文字颜色，不给每一格套一层透明度（弱的电视盒子上每层都要单独合成）', (tester) async {
    await pumpProxies(tester);
    // 节点 A 测过速（120 ms）：取数字那一段的颜色
    Color colorOf() {
      final latency = find.descendant(of: find.byKey(const ValueKey('tv-proxy-card-节点A')), matching: find.byType(LatencyText));
      final rich = tester.widget<RichText>(find.descendant(of: latency, matching: find.byType(RichText)));
      Color? color;
      rich.text.visitChildren((span) {
        if (span is TextSpan && span.text == '120') color = span.style!.color;
        return color == null;
      });
      return color!;
    }
    final before = colorOf();

    latencyTesting.value = true;
    addTearDown(() => latencyTesting.value = false);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    final latency = find.descendant(of: find.byKey(const ValueKey('tv-proxy-card-节点A')), matching: find.byType(LatencyText));
    expect(find.ancestor(of: find.descendant(of: latency, matching: find.byType(RichText)), matching: find.byType(AnimatedOpacity)), findsNothing);
    expect(find.ancestor(of: find.descendant(of: latency, matching: find.byType(RichText)), matching: find.byType(Opacity)), findsNothing);
    expect(colorOf().a, lessThan(before.a));
  });

  testWidgets('不在最左一列的节点按左键：先到左边的节点，到了最左一列再按才回到组', (tester) async {
    await pumpProxies(tester);
    expect(cardHasFocus(tester, 'tv-proxy-card-节点B'), isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(cardHasFocus(tester, 'tv-proxy-card-节点A'), isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(cardHasFocus(tester, 'tv-group-item-0'), isTrue);
  });

  testWidgets('系统字号放大：一格跟着变宽（少放一列），节点名不被挤得只剩半截', (tester) async {
    await pumpProxies(tester);
    final normal = tester.getSize(find.byKey(const ValueKey('tv-proxy-card-节点A'))).width;
    await pumpProxies(tester, textScale: 1.3);
    final large = tester.getSize(find.byKey(const ValueKey('tv-proxy-card-节点A'))).width;
    expect(large, greaterThan(normal * 1.2));
  });

  /// 焦点是否在 [key] 这一项（含它的子树）里
  bool focusIn(WidgetTester tester, String key) {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null) return false;
    final target = find.byKey(ValueKey(key), skipOffstage: false).evaluate().singleOrNull;
    if (target == null) return false;
    if (focused == target) return true;
    var hit = false;
    focused.visitAncestorElements((e) {
      if (e == target) {
        hit = true;
        return false;
      }
      return true;
    });
    return hit;
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key, [int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    }
  }

  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const left = LogicalKeyboardKey.arrowLeft;
  const right = LogicalKeyboardKey.arrowRight;

  testWidgets('最上一行按 ↑ 一次到测速；测速按 ↓ 回到来的那个节点，按 ← 回到正在显示的组，按 → 停住', (tester) async {
    await pumpProxies(tester);
    expect(focusIn(tester, 'tv-proxy-card-节点B'), isTrue);

    await press(tester, up);
    expect(focusIn(tester, 'tv-proxies-test'), isTrue);
    await press(tester, right);
    expect(focusIn(tester, 'tv-proxies-test'), isTrue);
    await press(tester, down);
    expect(focusIn(tester, 'tv-proxy-card-节点B'), isTrue);

    // 从左边那个节点上去，再下来还是它
    await press(tester, left);
    await press(tester, up);
    expect(focusIn(tester, 'tv-proxies-test'), isTrue);
    await press(tester, down);
    expect(focusIn(tester, 'tv-proxy-card-节点A'), isTrue);

    await press(tester, up);
    await press(tester, left);
    expect(focusIn(tester, 'tv-group-item-0'), isTrue);
    expect(find.byKey(const ValueKey('tv-proxy-card-节点A')), findsOneWidget);
  });

  testWidgets('从组按 → 进网格：落在这一组正在用的节点上（它不在最左一列），不按几何找最近的', (tester) async {
    await pumpProxies(tester);
    await press(tester, left, 2);
    expect(focusIn(tester, 'tv-group-item-0'), isTrue);

    await press(tester, right);
    expect(focusIn(tester, 'tv-proxy-card-节点B'), isTrue);
  });

  testWidgets('从组按 → 进网格：正在用的节点在下面没建出来的地方，也落在它上面，并滚进屏幕', (tester) async {
    await pumpProxies(tester, state: _buildState(nodes: 80, selected: {'-selector': 'n75'}));
    expect(focusIn(tester, 'tv-proxy-card-n75'), isTrue);
    // 往上翻到顶，再回组
    for (var i = 0; i < 20; i++) {
      await press(tester, up);
    }
    expect(focusIn(tester, 'tv-proxies-test'), isTrue);
    await press(tester, left);
    expect(focusIn(tester, 'tv-group-item-0'), isTrue);

    await press(tester, right);
    expect(focusIn(tester, 'tv-proxy-card-n75'), isTrue);
    final grid = tester.getRect(find.byType(GridView));
    final card = tester.getRect(find.byKey(const ValueKey('tv-proxy-card-n75')));
    expect(grid.contains(card.topLeft) && grid.contains(card.bottomRight), isTrue);
  });

  testWidgets('这一组自动选节点：从组按 → 到节点上，再按 ↑ 到测速', (tester) async {
    await pumpProxies(tester, chain: ['-auto']);
    expect(focusIn(tester, 'tv-group-item-2'), isTrue);

    await press(tester, right);
    expect(focusIn(tester, 'tv-proxy-card-节点D'), isTrue);
    await press(tester, up);
    expect(focusIn(tester, 'tv-proxies-test'), isTrue);
    await press(tester, left);
    expect(focusIn(tester, 'tv-group-item-2'), isTrue);
  });

  testWidgets('没连接：从组按 → 到节点上，按 ← 回到组', (tester) async {
    await pumpProxies(tester, proxyState: const ProxyStopped());
    expect(focusIn(tester, 'tv-group-item-0'), isTrue);

    await press(tester, right);
    expect(focusIn(tester, 'tv-proxy-card-节点B'), isTrue);
    await press(tester, left);
    await press(tester, left);
    expect(focusIn(tester, 'tv-group-item-0'), isTrue);
  });

  testWidgets('网格按行列号走：←→ 在一行里，到最右停住；↑↓ 按列；下一行短了，↓ 落在最后一个', (tester) async {
    // 1280 宽一行 4 个：n0..n3 / n4 n5
    await pumpProxies(tester, state: _buildState(nodes: 6, selected: {'-selector': 'n0'}));
    expect(focusIn(tester, 'tv-proxy-card-n0'), isTrue);

    await press(tester, right, 3);
    expect(focusIn(tester, 'tv-proxy-card-n3'), isTrue);
    await press(tester, right);
    expect(focusIn(tester, 'tv-proxy-card-n3'), isTrue);
    await press(tester, down);
    expect(focusIn(tester, 'tv-proxy-card-n5'), isTrue);
    await press(tester, down);
    expect(focusIn(tester, 'tv-proxy-card-n5'), isTrue);
    await press(tester, left);
    expect(focusIn(tester, 'tv-proxy-card-n4'), isTrue);
    await press(tester, up);
    expect(focusIn(tester, 'tv-proxy-card-n0'), isTrue);
    await press(tester, left);
    expect(focusIn(tester, 'tv-group-item-0'), isTrue);
  });

  testWidgets('网格滚动时，焦点那一格上下至少露出半行，不贴边', (tester) async {
    await pumpProxies(tester, state: _buildState(nodes: 80, selected: {'-selector': 'n0'}));
    final grid = tester.getRect(find.byType(GridView));
    final rowHeight = tester.getSize(find.byKey(const ValueKey('tv-proxy-card-n0'))).height;

    void check(int index) {
      final card = tester.getRect(find.byKey(ValueKey('tv-proxy-card-n$index')));
      final row = index ~/ 4;
      if (row > 0) expect(card.top - grid.top, greaterThanOrEqualTo(rowHeight / 2 - 0.5), reason: 'n$index 上沿');
      if (row < 19) expect(grid.bottom - card.bottom, greaterThanOrEqualTo(rowHeight / 2 - 0.5), reason: 'n$index 下沿');
    }

    for (var i = 1; i < 20; i++) {
      await press(tester, down);
      expect(focusIn(tester, 'tv-proxy-card-n${i * 4}'), isTrue);
      check(i * 4);
    }
    for (var i = 18; i >= 0; i--) {
      await press(tester, up);
      expect(focusIn(tester, 'tv-proxy-card-n${i * 4}'), isTrue);
      check(i * 4);
    }
  });

  testWidgets('组上按 ↑↓ 在组之间走：最下面的组按 ↓、最上面的组按 ↑ 都停住，不跳进网格', (tester) async {
    await pumpProxies(tester, state: _buildState(nodes: 40, selected: {'-selector': 'n0'}, autoNodes: 40));
    await press(tester, left);
    expect(focusIn(tester, 'tv-group-item-0'), isTrue);
    await press(tester, up);
    expect(focusIn(tester, 'tv-group-item-0'), isTrue);

    await press(tester, down, 2);
    expect(focusIn(tester, 'tv-group-item-2'), isTrue);
    expect(find.byKey(const ValueKey('tv-proxy-card-a0')), findsOneWidget);
    await press(tester, down);
    expect(focusIn(tester, 'tv-group-item-2'), isTrue);
    await press(tester, up);
    expect(focusIn(tester, 'tv-group-item-1'), isTrue);
  });

  testWidgets('按延迟排序、测速结果让拿着焦点的节点挪到最后（还没建出来的地方）：焦点跟着它，并滚进屏幕', (tester) async {
    SettingsStorage().proxiesSortMode = ProxiesSortMode.delay;
    await pumpProxies(tester, state: _buildState(nodes: 80, selected: {'-selector': 'n0'}, delayOf: (i) => 10 + i));
    expect(focusIn(tester, 'tv-proxy-card-n0'), isTrue);

    proxies.replace(_buildState(nodes: 80, selected: {'-selector': 'n0'}, delayOf: (i) => i == 0 ? 9999 : 10 + i));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(focusIn(tester, 'tv-proxy-card-n0'), isTrue);
    final grid = tester.getRect(find.byType(GridView));
    final card = tester.getRect(find.byKey(const ValueKey('tv-proxy-card-n0')));
    expect(grid.contains(card.topLeft) && grid.contains(card.bottomRight), isTrue);
  });

  testWidgets('拼块：左边的组一组，节点网格按列拼成一组，横竖的缝都是 4', (tester) async {
    await pumpProxies(tester);
    BorderRadius? radiusOf(String key) => tester
        .widget<TvSurface>(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TvSurface)))
        .radius;
    Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));
    const big = Radius.circular(Tiles.outer);
    const small = Radius.circular(Tiles.inner);

    expect(radiusOf('tv-group-item-0'), const BorderRadius.only(topLeft: big, topRight: big, bottomLeft: small, bottomRight: small));
    expect(radiusOf('tv-group-item-1'), const BorderRadius.all(small));
    expect(radiusOf('tv-group-item-2'), const BorderRadius.only(topLeft: small, topRight: small, bottomLeft: big, bottomRight: big));
    expect(rect('tv-group-item-1').top - rect('tv-group-item-0').bottom, Tiles.gap);

    // 两个节点排在同一行：左边一块的左边两角、右边一块的右边两角是大圆角
    expect(rect('tv-proxy-card-节点A').top, rect('tv-proxy-card-节点B').top);
    expect(radiusOf('tv-proxy-card-节点A'), const BorderRadius.only(topLeft: big, topRight: small, bottomLeft: big, bottomRight: small));
    expect(radiusOf('tv-proxy-card-节点B'), const BorderRadius.only(topLeft: small, topRight: big, bottomLeft: small, bottomRight: big));
    expect(rect('tv-proxy-card-节点B').left - rect('tv-proxy-card-节点A').right, Tiles.gap);
  });

  testWidgets('页边是安全区：左边的组离屏幕左边 48（Android TV 设计指南的 5%）', (tester) async {
    await pumpProxies(tester);
    expect(tester.getRect(find.byKey(const ValueKey('tv-group-item-0'))).left, 48);
  });

  testWidgets('拿到焦点的格子放大：不压到旁边的格子，也不被网格的边切掉', (tester) async {
    await pumpProxies(tester);
    for (final key in ['tv-proxy-card-节点A', 'tv-proxy-card-节点B']) {
      nodeOf(tester, key).requestFocus();
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
      final card = find.byKey(ValueKey(key));
      final painted = paintedRectOf(tester, card);
      expect(painted.width, greaterThan(tester.getSize(card).width), reason: '$key 放大了');
      expectNotClipped(tester, card);
      for (final other in find.byWidgetPredicate((w) => w is TvCard && w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('tv-proxy-card-')).evaluate()) {
        if (other.widget.key == ValueKey(key)) continue;
        final r = tester.getRect(find.byWidget(other.widget));
        final overlap = painted.intersect(r);
        expect(overlap.width <= 0.01 || overlap.height <= 0.01, isTrue, reason: '$key 放大后压到了 ${other.widget.key}');
      }
    }
  });

  testWidgets('左边的组拿到焦点放大：不被组列表的边切掉', (tester) async {
    await pumpProxies(tester);
    nodeOf(tester, 'tv-group-item-0').requestFocus();
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expectNotClipped(tester, find.byKey(const ValueKey('tv-group-item-0')));
  });


  testWidgets('读屏：正在看的组、正在用的节点读「已选中」，别的不读', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpProxies(tester);
    final state = _buildState();
    final at = state.groups.indexWhere((g) => g.tag == '-selector');
    final group = state.groups[at];
    for (final (key, selected) in [
      ('tv-group-item-$at', true),
      ('tv-group-item-${at == 0 ? 1 : 0}', false),
      ('tv-proxy-card-${group.selected}', true),
      ('tv-proxy-card-${group.items!.firstWhere((i) => i.tag != group.selected).tag}', false),
    ]) {
      final data = tester.getSemantics(find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TvSurface)).first).getSemanticsData();
      expect(data.flagsCollection.isSelected == Tristate.isTrue, selected, reason: key);
      expect(data.flagsCollection.isButton, isTrue, reason: key);
      expect(data.label, isNotEmpty, reason: key);
    }
    handle.dispose();
  });
}

/// 固定状态的 VpnBloc 替身
class _FixedVpnBloc extends VpnBloc {
  _FixedVpnBloc(this._fixed) : super(singBox: NoopFlutterSingBox());

  final VpnState _fixed;

  @override
  VpnState get state => _fixed;
}

/// 固定选中链路的 GroupCubit 替身
class _FixedGroupCubit extends GroupCubit {
  _FixedGroupCubit(this._fixed)
    : super(
        vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
        profileCubit: ProfileCubit(vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()), initialProfileId: 0),
        subscriptionItemCubit: SubscriptionItemCubit(),
      );

  final GroupState _fixed;

  @override
  GroupState get state => _fixed;
}

// 页面级依赖由 BlocProvider 提供，不再需要 StateWrapperVM 替身。

/// 手工构造两个 selector 分组：'-selector'（节点 A、B，选中 B）与 '-other'（节点 C，选中 C）
class _FakeProxiesCubit extends ProxiesCubit {
  _FakeProxiesCubit()
    : super(
        vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
        profileCubit: ProfileCubit(
          vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
          initialProfileId: 1,
        ),
        subscriptionItemCubit: SubscriptionItemCubit(),
        groupCubit: GroupCubit(
          vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
          profileCubit: ProfileCubit(
            vpnBloc: VpnBloc(singBox: NoopFlutterSingBox()),
            initialProfileId: 0,
          ),
          subscriptionItemCubit: SubscriptionItemCubit(),
        ),
      );

  ProxiesState _fixed = _buildState();

  @override
  ProxiesState get state => _fixed;

  /// 换了订阅：分组整个换成 [next]
  void replace(ProxiesState next) {
    _fixed = next;
    // ignore: invalid_use_of_visible_for_testing_member
    emit(_fixed);
  }

  /// 换节点：内核回推以后这一组的选中项变成新选的节点
  @override
  void selectProxy({required String groupTag, required String outboundTag}) {
    _fixed = _buildState(selected: {groupTag: outboundTag});
    // ignore: invalid_use_of_visible_for_testing_member
    emit(_fixed);
  }
}

/// [bigSelector]：换一个订阅，同名的 '-selector' 组里有 80 个节点，正在用的是最后一个 n79。
/// [nodes]：'-selector' 组里换成 n0..n(nodes-1)，正在用的看 [selected]
/// [delayOf]：n0..n(nodes-1) 都测过速，延迟按它给。
/// [autoNodes]：最后一组 '-auto' 改成能手动选的，里面是 a0..a(autoNodes-1)
ProxiesState _buildState({
  Map<String, String> selected = const {},
  bool bigSelector = false,
  int? nodes,
  int Function(int i)? delayOf,
  int? autoNodes,
}) {
  final count = nodes ?? (bigSelector ? 80 : null);
  final items = count != null
      ? [
          for (var i = 0; i < count; i++)
            ClientGroupItem(
              tag: 'n$i',
              type: OutboundType.selector,
              urlTestTime: delayOf == null ? 0 : 1000,
              urlTestDelay: delayOf?.call(i) ?? 0,
            ),
        ]
      : [
          ClientGroupItem(tag: '节点A', type: OutboundType.selector, urlTestTime: 1000, urlTestDelay: 120),
          ClientGroupItem(tag: '节点B', type: OutboundType.selector, urlTestTime: 0, urlTestDelay: 0),
        ];
  final others = [
    ClientGroupItem(tag: '节点C', type: OutboundType.selector, urlTestTime: 0, urlTestDelay: 0),
  ];
  final auto = autoNodes != null
      ? [for (var i = 0; i < autoNodes; i++) ClientGroupItem(tag: 'a$i', type: OutboundType.selector, urlTestTime: 0, urlTestDelay: 0)]
      : [ClientGroupItem(tag: '节点D', type: OutboundType.selector, urlTestTime: 0, urlTestDelay: 0)];
  return ProxiesState(
    singBox: null,
    groups: [
      ClientGroup(
        tag: '-selector',
        type: OutboundType.selector,
        selectable: true,
        selected: selected['-selector'] ?? (bigSelector ? 'n79' : '节点B'),
        isExpand: false,
        items: items,
      ),
      ClientGroup(
        tag: '-other',
        type: OutboundType.selector,
        selectable: true,
        selected: '节点C',
        isExpand: false,
        items: others,
      ),
      // 自动选节点的组：节点只能看、不能选
      ClientGroup(
        tag: '-auto',
        type: autoNodes != null ? OutboundType.selector : OutboundType.urltest,
        selectable: autoNodes != null,
        selected: autoNodes != null ? 'a0' : '节点D',
        isExpand: false,
        items: auto,
      ),
    ],
    groupItems: {...items, ...others, ...auto},
  );
}