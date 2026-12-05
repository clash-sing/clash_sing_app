import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection_slide.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 和设计稿对齐的几处动效。
void main() {
  Widget app(Widget child) => MaterialApp(
    theme: lightTheme,
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('测速时延迟数字变淡，约 900ms 后恢复', (tester) async {
    await tester.pumpWidget(app(const LatencyText(delay: 80, tested: true)));
    double opacity() => tester.widget<AnimatedOpacity>(find.byType(AnimatedOpacity)).opacity;
    expect(opacity(), 1);
    markLatencyTesting();
    await tester.pump();
    expect(opacity(), lessThan(0.5));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pump();
    expect(opacity(), 1);
    await tester.pumpAndSettle();
  });

  group('长列表里换选中项', () {
    // 新的样子从一个点铺开、盖过旧的样子。没有盖在列表上面的色块，也没有半透明的
    // 中间状态，文字全程看得清
    Widget row(bool selected, {bool still = false}) => MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: app(
        SizedBox(
          width: 300,
          child: SelectionReveal(
            selected: selected,
            builder: (context, selected) =>
                SizedBox(height: 50, child: Text(selected ? '选中的样子' : '没选中的样子')),
          ),
        ),
      ),
    );
    // 新样子露出来的那一圈有多大（0 到 1 之间是过渡中）
    Rect revealOf(WidgetTester tester, String text) {
      final clip = tester.widget<ClipPath>(find.ancestor(of: find.text(text), matching: find.byType(ClipPath)).first);
      expect(clip.clipBehavior, isNot(Clip.none));
      return clip.clipper!.getClip(const Size(300, 50)).getBounds();
    }

    testWidgets('换的过程中两种样子都在：旧的垫在下面，新的从一个点铺开；结束后只剩新的、不再裁切', (tester) async {
      await tester.pumpWidget(row(false));
      expect(find.text('没选中的样子'), findsOneWidget);
      expect(find.text('选中的样子'), findsNothing);

      await tester.pumpWidget(row(true));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('没选中的样子'), findsOneWidget);
      expect(find.text('选中的样子'), findsOneWidget);
      final early = revealOf(tester, '选中的样子');
      // 没点过这一块：从中心铺开
      expect(early.center.dx, closeTo(150, 0.5));
      expect(early.center.dy, closeTo(25, 0.5));
      expect(early.width, greaterThan(0));
      expect(early.width, lessThan(300));
      await tester.pump(const Duration(milliseconds: 100));
      expect(revealOf(tester, '选中的样子').width, greaterThan(early.width));
      // 宽度和单独一份时一样（撑满列表的宽）
      expect(tester.getSize(find.byType(SelectionReveal)).width, 300);

      await tester.pumpAndSettle();
      expect(find.text('没选中的样子'), findsNothing);
      expect(find.text('选中的样子'), findsOneWidget);
      final clip = tester.widget<ClipPath>(
        find.ancestor(of: find.text('选中的样子'), matching: find.byType(ClipPath)).first,
      );
      expect(clip.clipBehavior, Clip.none);
    });

    testWidgets('刚点过这一块：从手指落下的地方铺开', (tester) async {
      await tester.pumpWidget(row(false));
      final box = tester.getTopLeft(find.byType(SelectionReveal));
      await tester.tapAt(box + const Offset(40, 10));
      await tester.pumpWidget(row(true));
      await tester.pump(const Duration(milliseconds: 60));
      final r = revealOf(tester, '选中的样子');
      expect(r.center.dx, closeTo(40, 0.5));
      expect(r.center.dy, closeTo(10, 0.5));
      await tester.pumpAndSettle();
      // 铺到头时盖住最远的角
      expect(find.text('没选中的样子'), findsNothing);
    });

    testWidgets('在 SelectionSlide 里从一项换到另一项：深蓝滑过去，滑到哪里哪里露出选中的样子', (tester) async {
      Widget list(String selected) => app(
        SizedBox(
          width: 300,
          child: SelectionSlide(
            selectedId: selected,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final id in ['a', 'b', 'c'])
                  SelectionReveal(
                    id: id,
                    selected: id == selected,
                    builder: (context, on) => SizedBox(height: 50, child: Text('$id${on ? ' 选中' : ''}')),
                  ),
              ],
            ),
          ),
        ),
      );
      // 选中的那一份露出来的范围（这一项自己的坐标）
      Rect shownOf(String text) => tester
          .widget<ClipPath>(find.ancestor(of: find.text(text), matching: find.byType(ClipPath)).first)
          .clipper!
          .getClip(const Size(300, 50))
          .getBounds();

      await tester.pumpWidget(list('a'));
      await tester.pumpWidget(list('c'));
      // 第一帧：还没开始动，看到的仍是旧样子
      expect(shownOf('c 选中').isEmpty, isTrue);
      await tester.pump(); // 动画从这一帧起算
      await tester.pump(const Duration(milliseconds: 60));

      // 路上的三项都备着两份：a 是旧的，b 是经过的，c 是新的
      for (final id in ['a', 'b', 'c']) {
        expect(find.text(id), findsOneWidget);
        expect(find.text('$id 选中'), findsOneWidget);
      }
      // 三项露出来的是同一块深蓝（各自坐标差 50）：整行宽，高度是一项的高度
      final a = shownOf('a 选中'), b = shownOf('b 选中'), c = shownOf('c 选中');
      expect(a.width, 300);
      expect(a.height, closeTo(50, 0.01));
      expect(a.top, greaterThan(0));
      expect(a.top, lessThan(100));
      expect(b.top, closeTo(a.top - 50, 0.01));
      expect(c.top, closeTo(a.top - 100, 0.01));

      await tester.pumpAndSettle();
      expect(find.text('a'), findsOneWidget);
      expect(find.text('a 选中'), findsNothing);
      expect(find.text('b 选中'), findsNothing);
      expect(find.text('c 选中'), findsOneWidget);
      expect(find.text('c'), findsNothing);
    });

    testWidgets('在 SelectionSlide 里但旧的一项不在屏幕上：不滑，新的一项原地铺开', (tester) async {
      Widget list(String selected) => app(
        SizedBox(
          width: 300,
          child: SelectionSlide(
            selectedId: selected,
            child: SelectionReveal(
              id: 'c',
              selected: selected == 'c',
              builder: (context, on) => SizedBox(height: 50, child: Text(on ? 'c 选中' : 'c')),
            ),
          ),
        ),
      );
      await tester.pumpWidget(list('不在屏幕上的那一项'));
      await tester.pumpWidget(list('c'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      final r = revealOf(tester, 'c 选中');
      // 圆：从中心铺开
      expect(r.center.dx, closeTo(150, 0.5));
      expect(r.width, lessThan(300));
      await tester.pumpAndSettle();
      expect(find.text('c'), findsNothing);
    });

    testWidgets('换选中状态的第一帧不闪：还没开始动的时候看到的仍是旧样子', (tester) async {
      await tester.pumpWidget(row(false));
      await tester.pumpWidget(row(true));
      // 这一帧新样子已经在树里，但露出来的范围是空的
      expect(find.text('没选中的样子'), findsOneWidget);
      expect(revealOf(tester, '选中的样子').isEmpty, isTrue);
      await tester.pumpAndSettle();
    });

    testWidgets('系统关了动画：直接换', (tester) async {
      await tester.pumpWidget(row(false, still: true));
      await tester.pumpWidget(row(true, still: true));
      await tester.pump();
      expect(find.text('没选中的样子'), findsNothing);
      expect(find.text('选中的样子'), findsOneWidget);
    });
  });

  testWidgets('PressScale：按下缩小，松开恢复，不拦截里面的点击', (tester) async {
    var taps = 0;
    await tester.pumpWidget(app(PressScale(child: TextButton(onPressed: () => taps++, child: const Text('保存')))));
    double scale() => tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;
    final g = await tester.startGesture(tester.getCenter(find.text('保存')));
    await tester.pump();
    expect(scale(), lessThan(1));
    await g.up();
    await tester.pumpAndSettle();
    expect(scale(), 1);
    expect(taps, 1);
  });
}
