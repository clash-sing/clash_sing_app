import 'package:clash_sing_app/src/ui/widgets/mobile/bottom_fade.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 竖着滚的一块：下面还有内容时下沿渐隐（看得出还能往下滚），滚到底就不渐隐。
void main() {
  Future<void> pump(WidgetTester tester, double contentHeight, ScrollController c) => tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: SizedBox(
          width: 300,
          height: 200,
          child: BottomFade(
            child: SingleChildScrollView(
              controller: c,
              child: SizedBox(height: contentHeight, child: const Text('内容')),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('内容比这一块高：下沿渐隐；滚到底以后不渐隐；往回滚又渐隐', (tester) async {
    final c = ScrollController();
    addTearDown(c.dispose);
    await pump(tester, 600, c);
    // 量到尺寸以后的下一帧才加上遮罩
    await tester.pump();
    await tester.pump();
    expect(find.byType(ShaderMask), findsOneWidget);
    c.jumpTo(c.position.maxScrollExtent);
    await tester.pump();
    await tester.pump();
    expect(find.byType(ShaderMask), findsNothing);
    // 加上、去掉遮罩时滚动位置不丢
    expect(c.offset, c.position.maxScrollExtent);
    c.jumpTo(100);
    await tester.pump();
    await tester.pump();
    expect(find.byType(ShaderMask), findsOneWidget);
    expect(c.offset, 100);
  });

  testWidgets('内容放得下：不渐隐', (tester) async {
    final c = ScrollController();
    addTearDown(c.dispose);
    await pump(tester, 120, c);
    await tester.pump();
    await tester.pump();
    expect(find.byType(ShaderMask), findsNothing);
  });

  // 用键盘往下走时，焦点所在的那一行贴着下沿：渐隐会把它的焦点框淡掉
  testWidgets('用方向键走到里面时不渐隐；焦点走开、用鼠标点时照常渐隐', (tester) async {
    final nodes = [for (var i = 0; i < 20; i++) FocusNode()];
    final outside = FocusNode();
    [...nodes, outside].map((n) => n.dispose).forEach(addTearDown);
    await tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            Focus(focusNode: outside, child: const SizedBox(height: 40, width: 300)),
            SizedBox(
              width: 300,
              height: 200,
              child: BottomFade(
                child: ListView(
                  children: [
                    for (final node in nodes) Focus(focusNode: node, child: const SizedBox(height: 40)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final faded = find.byType(ShaderMask);
    expect(faded, findsOneWidget);
    outside.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(nodes.any((n) => n.hasFocus), isTrue, reason: '前提：焦点走进了列表');
    expect(faded, findsNothing);
    outside.requestFocus();
    await tester.pumpAndSettle();
    expect(faded, findsOneWidget);
    // 没有按着键：是鼠标点的
    nodes[1].requestFocus();
    await tester.pumpAndSettle();
    expect(faded, findsOneWidget);
  });
}
