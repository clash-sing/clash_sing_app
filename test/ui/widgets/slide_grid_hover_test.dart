import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上，一组「几个里选一个」里鼠标停着的底色：跟着鼠标走，中途不断。
void main() {
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});

  Future<TestGesture> open(WidgetTester tester, {bool still = false}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light, connected: false),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: still),
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 200,
                child: SlideGrid(
                  count: 4,
                  selected: 0,
                  itemHeight: 42,
                  gap: 4,
                  flat: true,
                  onSelect: (_) {},
                  itemBuilder: (context, i, selected) => Text('$i'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(400, 400));
    addTearDown(mouse.removePointer);
    return mouse;
  }

  /// 第 [i] 项的停留底色现在有多浓：0 看不见，1 是停稳的样子。
  double shade(WidgetTester tester, int i) {
    final card = find.byKey(ValueKey('slide-grid-card-$i'));
    if (card.evaluate().isEmpty) return 0;
    final fade = find.descendant(of: card, matching: find.byType(FadeTransition));
    return fade.evaluate().isEmpty ? 1 : tester.widget<FadeTransition>(fade).opacity.value;
  }

  testWidgets('慢慢从一项移到下一项，经过中间的空隙时底色不断', (tester) async {
    final mouse = await open(tester);
    await mouse.moveTo(const Offset(100, 46 + 20)); // 第 1 项里
    await tester.pumpAndSettle();
    expect(shade(tester, 1), 1);
    for (var y = 46 + 38.0; y <= 92 + 6; y++) {
      await mouse.moveTo(Offset(100, y));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(shade(tester, 1) + shade(tester, 2), greaterThan(0.9), reason: 'y=$y');
    }
    await tester.pumpAndSettle();
    expect((shade(tester, 1), shade(tester, 2)), (0, 1));
  }, variant: desktop);

  testWidgets('停上去、移开都是渐变的，90 毫秒走完', (tester) async {
    final mouse = await open(tester);
    for (final (at, end) in [(const Offset(100, 66), 1.0), (const Offset(400, 400), 0.0)]) {
      await mouse.moveTo(at);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 45));
      expect(shade(tester, 1), closeTo(0.5, 0.1), reason: '走到一半');
      await tester.pump(const Duration(milliseconds: 60));
      expect(shade(tester, 1), end);
    }
  }, variant: desktop);

  testWidgets('系统关了动画：直接变', (tester) async {
    final mouse = await open(tester, still: true);
    await mouse.moveTo(const Offset(100, 66));
    await tester.pump();
    await tester.pump();
    expect(shade(tester, 1), 1);
    // 移开、再移上去：每一次都直接变
    for (var i = 0; i < 2; i++) {
      await mouse.moveTo(const Offset(400, 400));
      await tester.pump();
      await tester.pump();
      expect(shade(tester, 1), 0);
      await mouse.moveTo(const Offset(100, 66));
      await tester.pump();
      await tester.pump();
      expect(shade(tester, 1), 1);
    }
  }, variant: desktop);

  testWidgets('刚移上去、底色还没出来就移开：不报错，再移上去照常出现', (tester) async {
    final mouse = await open(tester);
    await mouse.moveTo(const Offset(100, 66));
    await tester.pump();
    await mouse.moveTo(const Offset(400, 400));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(shade(tester, 1), 0);
    await mouse.moveTo(const Offset(100, 66));
    await tester.pumpAndSettle();
    expect(shade(tester, 1), 1);
  }, variant: desktop);

  testWidgets('空隙只算停留，点它不切换；最上、最下、左右两边不伸出这一组', (tester) async {
    final mouse = await open(tester);
    await mouse.moveTo(const Offset(201, 66));
    await tester.pumpAndSettle();
    expect([for (var i = 0; i < 4; i++) shade(tester, i)], [0, 0, 0, 0]);
    // 焦点框画在格子外面一点：不能因为留了空隙被裁掉
    final stack = tester.renderObject(find.descendant(of: find.byType(SlideGrid), matching: find.byType(Stack)).first);
    final inside = find.descendant(of: find.byType(SlideGrid), matching: find.byWidgetPredicate((w) => w is Positioned));
    for (final item in inside.evaluate()) {
      final box = item.findRenderObject()! as RenderBox;
      final at = box.localToGlobal(Offset.zero, ancestor: stack) & box.size;
      expect((Offset.zero & (stack as RenderBox).size).expandToInclude(at), Offset.zero & stack.size);
    }
  }, variant: desktop);
}
