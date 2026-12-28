import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_group_picker.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 主页展开的代理组只建看得见的那几行。
void main() {
  Widget app(
    List<GroupOption> options,
    int selected, {
    ValueChanged<int>? onSelect,
    bool open = true,
    TargetPlatform? platform,
  }) => MaterialApp(
    theme: lightTheme.copyWith(platform: platform),
    localizationsDelegates: S.localizationsDelegates,
    supportedLocales: S.supportedLocales,
    home: Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: HomeGroupPicker(open: open, options: options, selected: selected, onSelect: onSelect ?? (_) {}),
      ),
    ),
  );
  final many = [for (var i = 0; i < 300; i++) GroupOption(tag: 't$i', label: '节点 $i')];

  Widget trimmed(double trim, {int selected = 0, ValueChanged<int>? onSelect}) => MaterialApp(
    theme: lightTheme,
    locale: const Locale('zh'),
    localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: S.supportedLocales,
    home: Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: HomeGroupPicker(open: true, options: many, selected: selected, onSelect: onSelect ?? (_) {}, trim: trim),
      ),
    ),
  );

  /// 展开区里那个滚动区看得见的高度。
  double viewport(WidgetTester tester) => tester
      .state<ScrollableState>(find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(Scrollable)).first)
      .position
      .viewportDimension;

  testWidgets('主页给的裁剪量比能露出的高度还大：不报错，高度是 0；看不见的选项键盘够不着', (tester) async {
    final picked = <int>[];
    await tester.pumpWidget(trimmed(2000, onSelect: picked.add));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(viewport(tester), 0);
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
    }
    expect(picked, isEmpty);
  });

  test('展开后列表变矮了（字号调小、订阅更新后项少了）：裁剪量收到至少留一行；没变矮就不动', () {
    // 没变：原样
    expect(HomeGroupPicker.trimWithin(150, listThen: 362, listNow: 362, item: 52), 150);
    // 只剩一行 52：裁 150 会裁没，收到 0
    expect(HomeGroupPicker.trimWithin(150, listThen: 362, listNow: 52, item: 52), 0);
    // 剩三行 164：最多裁到剩一行
    expect(HomeGroupPicker.trimWithin(150, listThen: 362, listNow: 164, item: 52), 112);
    // 变高了也重新约束，但原来的量还放得下就不变
    expect(HomeGroupPicker.trimWithin(40, listThen: 164, listNow: 362, item: 52), 40);
    // 空了
    expect(HomeGroupPicker.trimWithin(150, listThen: 362, listNow: 0, item: 52), 0);
  });

  testWidgets('主页让它矮到不足一行：就是那么高，不自己撑回一行（撑回去页面会多滚，把代理组一行顶出屏幕）', (tester) async {
    // 六行半是 52 × 6.5 + 4 × 6 = 362；裁掉 332 剩 30
    await tester.pumpWidget(trimmed(332));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(HomeGroupPicker)).height - 4, closeTo(30, 0.5));
  });

  testWidgets('只露出一行、选中项在列表中段：展开后选中的那一行在看得见的地方', (tester) async {
    // 裁掉 310 剩 52，正好一行；选中第 11 行
    await tester.pumpWidget(trimmed(310, selected: 22));
    await tester.pumpAndSettle();
    expect(viewport(tester), closeTo(52, 0.5));
    // 可视区：展开区的下面 52（上面是一道 4 的缝）；选中的那一格：以两行字为中心的 52
    final view = tester.getRect(find.byType(HomeGroupPicker));
    final center = tester.getCenter(find.ancestor(of: find.text('节点 22'), matching: find.byType(NodeTileBody))).dy;
    expect(center - 26, greaterThanOrEqualTo(view.bottom - 52 - 0.5));
    expect(center + 26, lessThanOrEqualTo(view.bottom + 0.5));
  });

  testWidgets('300 项时树里只有看得见的几行（加上下各留的两行），不是 300 个', (tester) async {
    await tester.pumpWidget(app(many, 0));
    await tester.pumpAndSettle();
    final built = find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(Pressable)).evaluate().length;
    expect(built, greaterThan(6));
    expect(built, lessThan(30));
  });

  testWidgets('选中项在很后面：滚到它那里，它建出来了，能点它旁边的一项', (tester) async {
    int? picked;
    await tester.pumpWidget(app(many, 201, onSelect: (i) => picked = i));
    await tester.pumpAndSettle();
    // 展开是在已经打开的状态下建的，不会自己滚：手动滚过去
    final scrollable = find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(Scrollable));
    tester.state<ScrollableState>(scrollable).position.jumpTo(100 * (52.0 + Tiles.gap) - 52);
    await tester.pumpAndSettle();
    expect(find.text('节点 201'), findsOneWidget);
    expect(find.text('节点 0'), findsNothing);
    await tester.tap(find.text('节点 202'));
    expect(picked, 202);
  });

  testWidgets('项数少时全部建出来，和以前一样', (tester) async {
    await tester.pumpWidget(app(many.sublist(0, 6), 2));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(Pressable)), findsNWidgets(6));
  });

  testWidgets('不用滚的时候不加遮罩；要滚的时候才加', (tester) async {
    await tester.pumpWidget(app(many.sublist(0, 4), 0));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(ShaderMask)), findsNothing);
    await tester.pumpWidget(app(many, 0));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(ShaderMask)), findsOneWidget);
  });

  int visibleCells(WidgetTester tester) {
    final box = tester.getRect(find.byType(HomeGroupPicker));
    return find
        .descendant(of: find.byType(HomeGroupPicker), matching: find.byType(Pressable))
        .evaluate()
        .where((e) => tester.getRect(find.byElementPredicate((x) => x == e)).overlaps(box))
        .length;
  }

  testWidgets('滚到后面 → 收起 → 再展开：展开途中和展开后，看得见的地方都有格子', (tester) async {
    await tester.pumpWidget(app(many, 0));
    await tester.pumpAndSettle();
    final scrollable = find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(Scrollable));
    tester.state<ScrollableState>(scrollable).position.jumpTo(5000);
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(many, 0, open: false));
    await tester.pumpAndSettle();
    expect(find.byType(Pressable), findsNothing);
    await tester.pumpWidget(app(many, 0, open: true));
    await tester.pump(); // 开始
    await tester.pump(const Duration(milliseconds: 16)); // 滚动区挂上
    await tester.pump(const Duration(milliseconds: 100)); // 展开途中
    expect(visibleCells(tester), greaterThan(0), reason: '展开途中不该是空的');
    expect(find.text('节点 0'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(visibleCells(tester), greaterThan(4));
  });

  testWidgets('选中项在很后面：带动画展开后，滚到了它那里', (tester) async {
    await tester.pumpWidget(app(many, 201, open: false));
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(many, 201, open: true));
    await tester.pumpAndSettle();
    expect(find.text('节点 201'), findsOneWidget);
    expect(find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(ShaderMask)), findsOneWidget);
  });

  testWidgets('滚到后面时项数变少：下一帧就有格子，不空一帧', (tester) async {
    await tester.pumpWidget(app(many, 0));
    await tester.pumpAndSettle();
    final scrollable = find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(Scrollable));
    tester.state<ScrollableState>(scrollable).position.jumpTo(5000);
    await tester.pumpAndSettle();
    await tester.pumpWidget(app(many.sublist(0, 20), 0));
    expect(find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(Pressable)), findsWidgets);
  });

  testWidgets('格子第二行的小字是平常的粗细，和节点页的双列一样', (tester) async {
    await tester.pumpWidget(app([
      for (final name in ['node-a', 'node-b']) GroupOption(tag: name, label: '$name | IEPL', delay: 38, tested: true),
    ], 0));
    await tester.pumpAndSettle();
    final tails = tester.widgetList<RichText>(
      find.descendant(of: find.byType(HomeGroupPicker), matching: find.text('IEPL', findRichText: true)),
    );
    expect(tails.map((t) => t.text.style?.fontWeight ?? FontWeight.w400), [FontWeight.w400, FontWeight.w400]);
  });

  for (final (platform, bounces) in [
    (TargetPlatform.macOS, true),
    (TargetPlatform.windows, false),
    (TargetPlatform.android, false),
  ]) {
    testWidgets('滚到头还接着拉：${bounces ? '拉得动，松手回到头上' : '停在头上'}（${platform.name}）', (tester) async {
      await tester.pumpWidget(
        // 缓存的主题里记的是第一次建它时的平台
        app(many, 0, platform: platform),
      );
      await tester.pumpAndSettle();
      final position = tester
          .state<ScrollableState>(
            find.descendant(of: find.byType(HomeGroupPicker), matching: find.byType(Scrollable)).first,
          )
          .position;
      final at = tester.getCenter(find.byType(HomeGroupPicker));
      final hand = await tester.startGesture(at, kind: PointerDeviceKind.trackpad);
      await hand.panZoomUpdate(at, pan: const Offset(0, 40));
      await tester.pump(const Duration(milliseconds: 16));
      await hand.panZoomUpdate(at, pan: const Offset(0, 120));
      await tester.pump(const Duration(milliseconds: 16));
      expect(position.pixels, bounces ? lessThan(-10) : 0);
      expect(find.text('节点 0'), findsOneWidget);
      await hand.panZoomEnd();
      await tester.pumpAndSettle();
      expect(position.pixels, closeTo(0, 0.01));
    }, variant: TargetPlatformVariant.only(platform));
  }
}
