import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// TvFocusScope 测试：首帧自动聚焦首个可聚焦后代，以及焦点丢失后的方向键恢复。
///
/// 前置契约（T3）：TvCard 未提供 onActivate 时不可聚焦，
/// 因此「有可聚焦后代」的用例都需给卡片传 onActivate。
void main() {
  // Boilerplate：material_ui 的 MaterialApp + Scaffold，保证 Theme 可用
  // （TvCard 取的是 material_ui 的 Theme.of，须由同一库的 MaterialApp 提供主题）
  Widget boilerplate(Widget child) {
    return MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF6750A4)),
      ),
      home: Scaffold(body: Center(child: child)),
    );
  }

  // 两张可聚焦卡片（Column 竖排，方向遍历顺序自上而下）。
  // 卡片带 key：卸载单张卡片的用例依赖 key 才能真正移除对应 FocusNode，
  // 否则 Flutter 会按位置用新配置更新旧 State、节点不会卸载。
  Widget focusableCards({bool withA = true}) {
    return TvFocusScope(
      child: Column(
        children: [
          if (withA)
            TvCard(
              key: const ValueKey('a'),
              onActivate: () {},
              child: const Text('a'),
            ),
          TvCard(
            key: const ValueKey('b'),
            onActivate: () {},
            child: const Text('b'),
          ),
        ],
      ),
    );
  }

  testWidgets('无可聚焦后代时不抛错；有则首帧后自动聚焦第一个', (tester) async {
    // 无可聚焦后代：TvCard 未提供 onActivate 不可聚焦，首焦逻辑不应抛错
    await tester.pumpWidget(
      boilerplate(
        const TvFocusScope(
          key: ValueKey('no-focusable'),
          child: Column(
            children: [TvCard(child: Text('a')), TvCard(child: Text('b'))],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: '无可聚焦后代时首帧首焦逻辑不应抛错');

    // 有可聚焦后代：换 key 重建 scope 以重新触发首帧首焦，第一个 TvCard 获得焦点
    await tester.pumpWidget(boilerplate(focusableCards()));
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('a'))).hasFocus,
      isTrue,
      reason: '首帧后应自动聚焦第一个可聚焦后代',
    );
  });

  testWidgets('焦点被清空后按方向键恢复首焦', (tester) async {
    await tester.pumpWidget(boilerplate(focusableCards()));
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('a'))).hasFocus, isTrue);

    // 清空焦点：unfocus 后 primaryFocus 回退到外层 scope，卡片不再持有焦点
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('a'))).hasFocus,
      isFalse,
      reason: '前置条件：清空后卡片不应再持有焦点',
    );

    // 按方向键：恢复首焦（回到第一个 TvCard）
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('a'))).hasFocus,
      isTrue,
      reason: '焦点丢失后按方向键应恢复首焦',
    );
  });

  testWidgets('initialFocus 优先于首个可聚焦后代', (tester) async {
    final custom = FocusNode(debugLabel: 'custom');
    addTearDown(custom.dispose);

    await tester.pumpWidget(
      boilerplate(
        TvFocusScope(
          initialFocus: custom,
          child: Column(
            children: [
              TvCard(onActivate: () {}, child: const Text('a')),
              Focus(focusNode: custom, child: const Text('custom')),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(custom.hasFocus, isTrue, reason: '指定 initialFocus 时应优先聚焦它');
    expect(Focus.of(tester.element(find.text('a'))).hasFocus, isFalse);
  });

  testWidgets('聚焦节点被移除后按方向键恢复首焦', (tester) async {
    await tester.pumpWidget(boilerplate(focusableCards()));
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('a'))).hasFocus, isTrue);

    // 移除正持有焦点的卡片 a：其 FocusNode 被卸载，焦点被框架回退到外层
    // scope（不在内容区子树内），形成焦点丢失态
    await tester.pumpWidget(boilerplate(focusableCards(withA: false)));
    await tester.pumpAndSettle();
    expect(find.text('a'), findsNothing);
    expect(
      Focus.of(tester.element(find.text('b'))).hasFocus,
      isFalse,
      reason: '前置条件：节点移除后焦点不应自动落到剩余卡片上',
    );

    // 按方向键：恢复首焦（此时首个可聚焦后代为卡片 b）
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('b'))).hasFocus,
      isTrue,
      reason: '聚焦节点被移除后按方向键应恢复首焦',
    );
  });

  testWidgets('对话框遮挡期间方向键不把焦点恢复进不可见内容区', (tester) async {
    // 首页：TvFocusScope 内容区（卡片 a）+ 打开对话框的卡片。
    // 用对话框而非 opaque 路由遮挡：opaque 路由会整体卸载下层子树
    // （TvFocusScope 钩子随之注销），对话框（非 opaque）下页面仍在树中、
    // 钩子仍活跃，是 T11 守卫的真实触发场景
    await tester.pumpWidget(
      boilerplate(
        TvFocusScope(
          child: Column(
            children: [
              TvCard(
                key: const ValueKey('a'),
                onActivate: () {},
                child: const Text('a'),
              ),
              Builder(
                builder: (ctx) => TvCard(
                  onActivate: () => showDialog<void>(
                    context: ctx,
                    builder: (_) => const AlertDialog(content: Text('dialog')),
                  ),
                  child: const Text('open-dialog'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('a'))).hasFocus, isTrue);

    // 打开对话框遮挡页面
    await tester.tap(find.text('open-dialog'));
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsOneWidget);

    // 逐层 unfocus 直至焦点落在根 scope：根 scope 是本 scope 的祖先，
    // 无守卫时方向键会走兜底二把焦点恢复进对话框背后的内容区
    var primary = FocusManager.instance.primaryFocus;
    while (primary != null) {
      final before = primary;
      primary.unfocus();
      await tester.pumpAndSettle();
      primary = FocusManager.instance.primaryFocus;
      if (identical(primary, before)) break;
    }

    // 按方向键：页面被对话框遮挡，不允许把焦点恢复进不可见内容区
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('a'))).hasFocus,
      isFalse,
      reason: '对话框遮挡期间方向键不应把焦点恢复进不可见内容区',
    );

    // 关闭对话框后（路由重新置顶）恢复机制应重新生效
    Navigator.of(tester.element(find.text('dialog'))).pop();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('a'))).hasFocus,
      isTrue,
      reason: '对话框关闭后方向键应恢复首焦',
    );
  });

  testWidgets('forgetFocusIn：记着的那一项已经从树上拆掉了也不出错', (tester) async {
    var active = 0;
    var showA = true;
    late StateSetter rebuild;
    late BuildContext page;
    await tester.pumpWidget(boilerplate(StatefulBuilder(builder: (context, setState) {
      rebuild = setState;
      return TvFocusScope(
        activeKey: active,
        child: Column(children: [
          if (showA) TvCard(key: const ValueKey('a'), onActivate: () {}, child: const Text('a')),
          Builder(builder: (context) {
            page = context;
            return TvCard(key: const ValueKey('b'), onActivate: () {}, child: const Text('b'));
          }),
        ]),
      );
    })));
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('a'))).hasFocus, isTrue);

    // 切到另一块：「a」记在第 0 块名下；然后「a」被拆掉
    rebuild(() => active = 1);
    await tester.pumpAndSettle();
    rebuild(() => showA = false);
    await tester.pumpAndSettle();

    TvFocusScope.forgetFocusIn(page);
    expect(tester.takeException(), isNull);
  });
}
