import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/follow_content_physics.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection_slide.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 基础组件几处问题的回归测试。
void main() {
  Widget app(Widget child) => MaterialApp(
    theme: lightTheme,
    home: Scaffold(body: Center(child: child)),
  );

  group('SelectionReveal 换选中项时，能点、能聚焦的那一份始终是同一个', () {
    Widget row(bool selected, VoidCallback onTap) => app(
      SizedBox(
        width: 300,
        child: SelectionReveal(
          selected: selected,
          builder: (context, selected) => Tile(
            radius: BorderRadius.zero,
            selected: selected,
            onTap: onTap,
            child: Text(selected ? '选中的样子' : '没选中的样子'),
          ),
        ),
      ),
    );

    testWidgets('键盘焦点留在这一块上', (tester) async {
      await tester.pumpWidget(row(false, () {}));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus;
      expect(focused?.context, isNotNull);
      expect(find.descendant(of: find.byType(SelectionReveal), matching: find.byWidget(focused!.context!.widget)), findsOneWidget);

      await tester.pumpWidget(row(true, () {}));
      await tester.pump(const Duration(milliseconds: 100));
      expect(FocusManager.instance.primaryFocus, same(focused));
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(focused));
    });

    testWidgets('读屏看到的是同一个节点（编号不变），过渡期间只有一个', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(row(false, () {}));
      final before = tester.getSemantics(find.bySemanticsLabel('没选中的样子')).id;

      await tester.pumpWidget(row(true, () {}));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.bySemanticsLabel('没选中的样子'), findsNothing);
      expect(find.bySemanticsLabel('选中的样子'), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel('选中的样子')).id, before);
      await tester.pumpAndSettle();
      expect(tester.getSemantics(find.bySemanticsLabel('选中的样子')).id, before);
      handle.dispose();
    });

    testWidgets('过渡期间点一下只响应一次（垫在下面的旧样子不接点击）', (tester) async {
      var taps = 0;
      await tester.pumpWidget(row(false, () => taps++));
      await tester.pumpWidget(row(true, () => taps++));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byType(SelectionReveal));
      await tester.pumpAndSettle();
      expect(taps, 1);
    });
  });

  testWidgets('标题栏最靠边的圆形按钮：圆的边和页面内容的边对齐，可点的 48 整个都能点到', (tester) async {
    var left = 0, right = 0;
    await tester.pumpWidget(
      app(
        SizedBox(
          width: 340,
          // 页面内容的左右边距是 14
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14 - PageTitle.edgeInset),
            child: PageTitle(
              title: '标题',
              leading: RoundIconButton(icon: CsIcons.arrowBack, tooltip: 'back', onTap: () => left++),
              actions: [RoundIconButton(icon: CsIcons.add, tooltip: 'add', onTap: () => right++)],
            ),
          ),
        ),
      ),
    );
    final page = tester.getRect(find.byType(SizedBox).first);
    final l = tester.getRect(find.byType(RoundIconButton).first);
    final r = tester.getRect(find.byType(RoundIconButton).last);
    // 看得见的圆是 38，在 48 的可点范围里居中：圆的边 = 可点范围的边 + 5
    expect(l.left + 5, closeTo(page.left + 14, 0.01));
    expect(r.right - 5, closeTo(page.right - 14, 0.01));
    expect(l.width, 48);
    await tester.tapAt(Offset(l.left + 2, l.center.dy));
    await tester.tapAt(Offset(r.right - 2, r.center.dy));
    expect(left, 1);
    expect(right, 1);
    await tester.pumpAndSettle();
  });

  group('ExpandFollow：展开区开合时页面该在哪里', () {
    test('从静止开始：展开记下收起时的位置，收起记下展开时的位置', () {
      final f = ExpandFollow();
      f.start(opening: true, gapFromEnd: 30, measureSlack: () => 120);
      expect((f.closedGap, f.openGap, f.slack), (30, 0, 120));
      expect(f.pixelsFor(500, 0), 470);
      expect(f.pixelsFor(500, 1), 500);
      f.finish();
      f.start(opening: false, gapFromEnd: 12, measureSlack: () => 999);
      expect((f.closedGap, f.openGap, f.slack), (30, 12, 120));
    });

    test('开合到一半再点一次：沿原来的路线折回，不重新量（重新量会让页面跳一下）', () {
      final f = ExpandFollow();
      f.start(opening: true, gapFromEnd: 30, measureSlack: () => 120);
      final mid = f.pixelsFor(400, 0.5);
      // 半路上：此刻量到的值都是中间状态，不能当端点用
      f.start(opening: false, gapFromEnd: 77, measureSlack: () => 0);
      expect((f.closedGap, f.openGap, f.slack), (30, 0, 120));
      expect(f.pixelsFor(400, 0.5), mid);
    });

    test('不在开合中时不干预', () {
      final f = ExpandFollow();
      expect(f.active, isFalse);
      f.start(opening: true, gapFromEnd: 0, measureSlack: () => 0);
      expect(f.active, isTrue);
      f.finish();
      expect(f.active, isFalse);
    });
  });

  testWidgets('页面大标题读屏报「标题」，可以按标题跳过去；有没有两边的按钮都一样', (tester) async {
    final handle = tester.ensureSemantics();
    for (final page in [
      const PageTitle(title: '设置'),
      PageTitle(
        title: '编辑订阅',
        leading: RoundIconButton(icon: CsIcons.arrowBack, tooltip: 'back', onTap: () {}),
      ),
    ]) {
      await tester.pumpWidget(app(SizedBox(width: 340, child: page)));
      expect(
        tester.getSemantics(find.text(page.title)),
        isSemantics(label: page.title, isHeader: true),
        reason: page.title,
      );
    }
    handle.dispose();
  });
}
