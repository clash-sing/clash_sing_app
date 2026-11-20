import 'package:clash_sing_app/src/ui/widgets/mobile/edge_fade.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 横着滚的一排在桌面上也要能滚：桌面没有手指，只有鼠标。
void main() {
  late ScrollController strip;
  late ScrollController page;

  Future<void> pump(WidgetTester tester, {double stripWidth = 1200, TextDirection direction = TextDirection.ltr, ScrollController? plain}) async {
    strip = ScrollController();
    page = ScrollController();
    addTearDown(strip.dispose);
    addTearDown(page.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => Directionality(textDirection: direction, child: child!),
        home: Scaffold(
          body: SingleChildScrollView(
            controller: page,
            child: Column(
              children: [
                SizedBox(
                  height: 48,
                  child: EdgeFade(
                    child: SingleChildScrollView(
                      controller: strip,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(width: stripWidth, height: 48, key: const ValueKey('row')),
                    ),
                  ),
                ),
                // 对照：同样的一排，不包 EdgeFade
                if (plain != null)
                  SizedBox(
                    height: 48,
                    child: SingleChildScrollView(
                      controller: plain,
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(width: stripWidth, height: 48, key: const ValueKey('plain')),
                    ),
                  ),
                const SizedBox(height: 2000),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('按住鼠标拖，这一排跟着走', (tester) async {
    await pump(tester);
    await tester.drag(find.byKey(const ValueKey('row')), const Offset(-200, 0), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(strip.offset, greaterThan(100));
  });

  testWidgets('鼠标停在这一排上滚滚轮，这一排横着走，页面不动', (tester) async {
    await pump(tester);
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    final at = tester.getCenter(find.byType(EdgeFade));
    await tester.sendEventToBinding(pointer.hover(at));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
    await tester.pumpAndSettle();
    expect(strip.offset, greaterThan(100));
    expect(page.offset, 0);
  });

  testWidgets('这一排放得下、滚不动时，滚轮照常滚页面', (tester) async {
    await pump(tester, stripWidth: 300);
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    final at = tester.getCenter(find.byType(EdgeFade));
    await tester.sendEventToBinding(pointer.hover(at));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
    await tester.pumpAndSettle();
    expect(page.offset, greaterThan(100));
  });

  testWidgets('触控板的双轴滚动（主要是竖向，带一点横向）：这一排不动，页面照常滚', (tester) async {
    await pump(tester);
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(pointer.hover(tester.getCenter(find.byType(EdgeFade))));
    await tester.sendEventToBinding(pointer.scroll(const Offset(-3, 40)));
    await tester.pumpAndSettle();
    expect(strip.offset, 0);
    expect(page.offset, greaterThan(30));
  });

  testWidgets('按住 Shift 滚滚轮：框架自己会横着滚，这一排的表现和不包 EdgeFade 的一排一样', (tester) async {
    for (final direction in TextDirection.values) {
      final plain = ScrollController();
      await pump(tester, direction: direction, plain: plain);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      final pointer = TestPointer(1, PointerDeviceKind.mouse);
      await tester.sendEventToBinding(pointer.hover(tester.getCenter(find.byKey(const ValueKey('plain')))));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.sendEventToBinding(pointer.hover(tester.getCenter(find.byType(EdgeFade))));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(strip.offset, plain.offset, reason: '$direction');
      expect(page.offset, 0, reason: '$direction');
      plain.dispose();
      await tester.pumpWidget(const SizedBox());
    }
  });
}
