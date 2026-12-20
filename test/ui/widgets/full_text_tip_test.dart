import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 写不全的名字：鼠标停着时显示全名。写得全的不出提示。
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
}
