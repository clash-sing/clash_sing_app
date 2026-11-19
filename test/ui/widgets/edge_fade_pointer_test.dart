import 'package:clash_sing_app/src/ui/widgets/mobile/edge_fade.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 横着滚的一排在桌面上也要能滚：桌面没有手指，只有鼠标。
void main() {
  late ScrollController strip;
  late ScrollController page;

  Future<void> pump(WidgetTester tester, {double stripWidth = 1200}) async {
    strip = ScrollController();
    page = ScrollController();
    addTearDown(strip.dispose);
    addTearDown(page.dispose);
    await tester.pumpWidget(
      MaterialApp(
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
}
