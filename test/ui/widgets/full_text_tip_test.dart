import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 写不全的名字：鼠标停着时、或用键盘把焦点移到它所在的那一行时显示全名。写得全的不出提示。
void main() {
  const long = 'node-a 很长很长很长很长很长很长很长的名字';

  Future<TestGesture> hover(WidgetTester tester, String text, {double width = 120}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: width,
              child: FullTextTip(
                message: '$text（全）',
                child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.text(text)));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    return mouse;
  }

  testWidgets('写不全：停着出现全名，移开消失', (tester) async {
    final mouse = await hover(tester, long);
    expect(find.text('$long（全）'), findsOneWidget);
    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.text('$long（全）'), findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('写得全：不出现', (tester) async {
    await hover(tester, 'node-a', width: 400);
    expect(find.text('node-a（全）'), findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('触控的平台：不出现', (tester) async {
    await hover(tester, long);
    expect(find.text('$long（全）'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  /// 一行可以聚焦的东西（宽 300），左边 [width] 宽放名字；下面还有一颗键，Tab 能移过去。
  Future<void> focusRow(WidgetTester tester, String text, {double width = 120}) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Focus(
                key: const ValueKey('row'),
                child: Builder(
                  builder: (context) => GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Focus.of(context).requestFocus(),
                    child: SizedBox(
                      width: 300,
                      height: 40,
                      child: Row(
                        children: [
                          SizedBox(
                            width: width,
                            child: FullTextTip(
                              message: '$text（全）',
                              child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              TextButton(onPressed: () {}, child: const Text('下一个')),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('写不全：Tab 到这一行出现全名，焦点移走消失', (tester) async {
    await focusRow(tester, long);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text(long))).hasPrimaryFocus, isTrue);
    expect(find.text('$long（全）'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(find.text('$long（全）'), findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('写得全：Tab 到这一行不出现', (tester) async {
    await focusRow(tester, 'node-a', width: 280);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('node-a'))).hasPrimaryFocus, isTrue);
    expect(find.text('node-a（全）'), findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('用鼠标点这一行拿到焦点：鼠标移开后不留着提示', (tester) async {
    await focusRow(tester, long);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    // 点在这一行的右半边，不在名字上
    final at = tester.getTopLeft(find.byKey(const ValueKey('row'))) + const Offset(260, 20);
    await mouse.addPointer(location: at);
    await mouse.down(at);
    await mouse.up();
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text(long))).hasPrimaryFocus, isTrue);
    await mouse.moveTo(const Offset(700, 500));
    await tester.pumpAndSettle();
    expect(find.text('$long（全）'), findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('触控的平台：Tab 到这一行不出现', (tester) async {
    await focusRow(tester, long);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text(long))).hasPrimaryFocus, isTrue);
    expect(find.text('$long（全）'), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  testWidgets('外面只是圈住一组的焦点节点：组里别的东西拿到焦点时不出现', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FocusTraversalGroup(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 120,
                  child: FullTextTip(
                    message: '$long（全）',
                    child: Text(long, maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
                TextButton(onPressed: () {}, child: const Text('下一个')),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    expect(Focus.of(tester.element(find.text('下一个'))).hasFocus, isTrue);
    expect(find.text('$long（全）'), findsNothing);
  }, variant: TargetPlatformVariant.desktop());
}
