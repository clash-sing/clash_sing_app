import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 系统关了动画时，一组「几个里选一个」里鼠标停着的底色直接出现、直接去掉。
void main() {
  final desktop = TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS});
  const outside = Offset(400, 400);
  Offset cell(int i) => Offset(100, i * 46 + 20);

  Future<TestGesture> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light, connected: false),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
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
    await mouse.addPointer(location: outside);
    addTearDown(mouse.removePointer);
    return mouse;
  }

  /// 看得见停留底色的是哪几项。
  Set<int> lit(WidgetTester tester) => {
    for (var i = 0; i < 4; i++)
      if (find.byKey(ValueKey('slide-grid-card-$i')).evaluate().isNotEmpty &&
          tester
                  .widget<FadeTransition>(
                    find.descendant(
                      of: find.byKey(ValueKey('slide-grid-card-$i')),
                      matching: find.byType(FadeTransition),
                    ),
                  )
                  .opacity
                  .value >
              0)
        i,
  };

  Future<void> move(WidgetTester tester, TestGesture mouse, Offset to, Set<int> want) async {
    await mouse.moveTo(to);
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull, reason: '鼠标移动不应当在构建途中改外面的状态');
    expect(lit(tester), want);
  }

  testWidgets('从一格移到另一格、移出去、移回同一格：底色跟着走，不抛异常', (tester) async {
    final mouse = await open(tester);
    await move(tester, mouse, cell(1), {1});
    await move(tester, mouse, cell(2), {2});
    await move(tester, mouse, cell(3), {3});
    await move(tester, mouse, outside, {});
    await move(tester, mouse, cell(3), {3});
    await move(tester, mouse, outside, {});
  }, variant: desktop);

  testWidgets('同一帧里移走又移回：底色还在', (tester) async {
    final mouse = await open(tester);
    await move(tester, mouse, cell(1), {1});
    await mouse.moveTo(outside);
    await mouse.moveTo(cell(1));
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(lit(tester), {1});
  }, variant: desktop);
}
