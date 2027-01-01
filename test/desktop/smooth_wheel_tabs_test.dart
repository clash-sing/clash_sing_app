import 'package:clash_sing_app/src/desktop/smooth_wheel.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/edge_fade.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Binding extends AutomatedTestWidgetsFlutterBinding with SmoothWheel {}

/// Windows 上滚轮是一小步一小步走的：横着滚的一排（代理组标签）每一步都要接到。
void main() {
  _Binding();
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  late ScrollController strip;
  late ScrollController page;

  /// 一排横着能滚 1200 的内容，外面是能竖着滚的页面。
  Future<void> open(WidgetTester tester, {double at = 0}) async {
    strip = ScrollController(initialScrollOffset: at);
    page = ScrollController(initialScrollOffset: 200);
    addTearDown(strip.dispose);
    addTearDown(page.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ListView(
          controller: page,
          children: [
            const SizedBox(height: 300),
            SizedBox(
              height: 48,
              child: EdgeFade(
                child: ListView(
                  controller: strip,
                  scrollDirection: Axis.horizontal,
                  children: const [SizedBox(width: 2000)],
                ),
              ),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(strip.position.maxScrollExtent, 1200, reason: '测试的前提');
  }

  Future<void> wheel(WidgetTester tester, double dy) => tester.sendEventToBinding(
    PointerScrollEvent(position: tester.getCenter(find.byType(EdgeFade)), scrollDelta: Offset(0, dy)),
  );

  Future<void> frames(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(microseconds: 16667));
    }
  }

  for (final (way, from, dy) in [('往前', 0.0, 100.0), ('往回', 1000.0, -100.0)]) {
    testWidgets('$way滚一格：分成小步走满一格，页面不动', (tester) async {
      await open(tester, at: from);
      await wheel(tester, dy);
      await frames(tester, 1);
      expect((strip.offset - from).abs(), inExclusiveRange(1, 60), reason: '是走过去的，不是跳过去的');
      await tester.pumpAndSettle();
      expect(strip.offset, closeTo(from + dy, 0.001), reason: '一格应当走满 100');
      expect(page.offset, 200);
    }, variant: windows);

    testWidgets('$way连着滚 6 格：走满 6 格', (tester) async {
      await open(tester, at: from);
      for (var i = 0; i < 6; i++) {
        await wheel(tester, dy);
        await frames(tester, 3);
      }
      await tester.pumpAndSettle();
      expect(strip.offset, closeTo(from + dy * 6, 0.001), reason: '六格应当走满 600');
      expect(page.offset, 200);
    }, variant: windows);
  }

  for (final (way, from, dy, end) in [('结尾', 1160.0, 100.0, 1200.0), ('开头', 40.0, -100.0, 0.0)]) {
    testWidgets('滑到一半到了$way：停在头上，剩下的几步不推外面的页面；再滚一格才滚页面', (tester) async {
      await open(tester, at: from);
      await wheel(tester, dy);
      await tester.pumpAndSettle();
      expect(strip.offset, end, reason: '应当走到头');
      expect(page.offset, 200);
      await wheel(tester, dy);
      await tester.pumpAndSettle();
      expect(strip.offset, end);
      expect(page.offset, closeTo(200 + dy, 0.001));
    }, variant: windows);
  }

  testWidgets('滑到半路往回滚：从当时的位置往回走满一格', (tester) async {
    await open(tester, at: 600);
    await wheel(tester, 100);
    await frames(tester, 3);
    final at = strip.offset;
    expect(at, greaterThan(630), reason: '每一帧都应当在走');
    await wheel(tester, -100);
    await tester.pumpAndSettle();
    expect(strip.offset, closeTo(at - 100, 0.001));
  }, variant: windows);
}
