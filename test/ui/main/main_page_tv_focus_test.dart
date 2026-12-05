import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/main/tv/main_page_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// MainPageTv 方向键焦点的回归测试（遥控器 LEFT 回 rail）。
///
/// 背景：rail 位于 shell 路由的 FocusScope，而各页面内容位于 branch Navigator 自己的
/// 路由 FocusScope 内。框架的方向遍历只在 primaryFocus 的 nearestScope 内搜索，且路由
/// scope 的 directionalTraversalEdgeBehavior 默认为 stop（到边界即停、不上溯父 scope），
/// 因此内容区按左键到不了 rail——需要 MainPageTv 自己接管左键。
void main() {
  /// 内容页：两张横排卡片，供「内容区内左移」用例使用
  Widget branchPage({bool horizontal = false}) {
    final cards = [
      TvCard(key: const ValueKey('left'), onActivate: () {}, child: const Text('card-left')),
      TvCard(key: const ValueKey('right'), onActivate: () {}, child: const Text('card-right')),
    ];
    return Scaffold(
      body: horizontal
          ? Row(children: [for (final c in cards) Expanded(child: c)])
          : Column(children: cards),
    );
  }

  /// 与生产同构：5 个 branch（rail 映射 [0,1,2,4]）+ 生产 MainPageTv
  Future<GoRouter> pumpMainPage(WidgetTester tester, {bool horizontal = false}) async {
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
                routes: [
                  GoRoute(path: path, builder: (c, s) => branchPage(horizontal: horizontal)),
                ],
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

  /// 某个 rail 入口是否持有焦点（label 文本在入口的 Focus 子树内）
  bool railEntryFocused(WidgetTester tester, String label) =>
      Focus.of(tester.element(find.text(label))).hasFocus;

  /// 内容区是否持有焦点（同一页两张卡片等宽竖排，框架遍历的平手判定不保证选中哪张）
  bool contentFocused(WidgetTester tester) =>
      Focus.of(tester.element(find.text('card-left'))).hasFocus ||
      Focus.of(tester.element(find.text('card-right'))).hasFocus;

  testWidgets('内容区左边缘按左键：焦点交给 rail 当前页面对应的入口', (tester) async {
    await pumpMainPage(tester);
    // 前置：TvFocusScope 已把首焦交给内容页第一张卡片
    expect(Focus.of(tester.element(find.text('card-left'))).hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();

    expect(railEntryFocused(tester, 'Homepage'), isTrue, reason: '左键应把焦点交给 rail');
    expect(Focus.of(tester.element(find.text('card-left'))).hasFocus, isFalse);
  });

  testWidgets('内容区内还有左侧可聚焦项时：左键先左移，不越界夺焦', (tester) async {
    await pumpMainPage(tester, horizontal: true);
    // 先右移到右卡片，构造「左侧还有卡片」的中间态
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('card-right'))).hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();

    expect(
      Focus.of(tester.element(find.text('card-left'))).hasFocus,
      isTrue,
      reason: '内容区内部仍有左移目标时不应跳 rail',
    );
    expect(railEntryFocused(tester, 'Homepage'), isFalse);
  });

  testWidgets('rail 上按左键不夺焦，按右键能回到内容区', (tester) async {
    await pumpMainPage(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(railEntryFocused(tester, 'Homepage'), isTrue);

    // rail 已是横向最左，再按左键焦点应留在 rail（rail 在 shell scope 内自成一组）
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(railEntryFocused(tester, 'Homepage'), isTrue, reason: 'rail 内按左键不应改变焦点');

    // 右移回内容区：rail 所在 scope 能看到内容区节点（内容是其子树），框架可正常遍历
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('card-left'))).hasFocus,
      isTrue,
      reason: 'rail 按右键应回到内容区',
    );
  });

  testWidgets('rail 切换页面后回内容区再按左键：落在新页面对应的 rail 入口', (tester) async {
    await pumpMainPage(tester);

    // 遥控器路径：内容区 → rail → 下移到 Subscriptions（rail 2 = branch 2）→ OK 切页
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(railEntryFocused(tester, 'Subscriptions'), isTrue, reason: 'rail 内下移应停在 rail 内');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    // 前置条件：切页时框架把焦点交回新路由 scope、rail 焦点环随之消失，
    // 这是预期交互，不是 bug，不要「顺手修」；下面的右移即从该状态进场
    expect(railEntryFocused(tester, 'Subscriptions'), isFalse, reason: '切页后焦点已不在 rail');

    // 右移回内容区，再按左键：应回到「当前页面」的入口 Subscriptions，而非固定的 Homepage
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(contentFocused(tester), isTrue, reason: 'rail 按右键应进入内容区');

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(railEntryFocused(tester, 'Subscriptions'), isTrue, reason: 'rail 焦点应与当前页面一致');
    expect(railEntryFocused(tester, 'Homepage'), isFalse);
  });

  testWidgets('长按左键（KeyRepeat）同样能到达 rail', (tester) async {
    await pumpMainPage(tester);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();

    expect(railEntryFocused(tester, 'Homepage'), isTrue, reason: '遥控器长按左键应能到达 rail');
  });
}
