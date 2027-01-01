import 'dart:ui' as ui;

import 'package:clash_sing_app/src/ui/widgets/content_swap.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 一小块内容换成另一份（换了节点以后状态带里的节点名）：原位淡出淡入，不移动。
void main() {
  Widget host(Object id, String text, {bool still = false, double height = 20}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: ContentSwap(id: id, child: SizedBox(height: height, child: Text(text))),
        ),
      ),
    ),
  );

  testWidgets('换了一份：旧的和新的在同一个位置交叠着换，走完只剩新的', (tester) async {
    await tester.pumpWidget(host('a', 'node-a'));
    final at = tester.getTopLeft(find.text('node-a'));
    await tester.pumpWidget(host('b', 'node-b'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('node-a'), findsOneWidget);
    expect(find.text('node-b'), findsOneWidget);
    // 不移动：两份的左上角是同一个点
    expect(tester.getTopLeft(find.text('node-a')), at);
    expect(tester.getTopLeft(find.text('node-b')), at);
    await tester.pumpAndSettle();
    expect(find.text('node-a'), findsNothing);
    expect(find.text('node-b'), findsOneWidget);
  });

  testWidgets('新的一份更高（名字折成两行）：高度平滑地长，不是一下子把下面的内容推开', (tester) async {
    await tester.pumpWidget(host('a', 'node-a'));
    await tester.pumpWidget(host('b', 'node-b', height: 40));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.getSize(find.byType(ContentSwap)).height, inExclusiveRange(20, 40));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(ContentSwap)).height, 40);
  });

  testWidgets('是同一份、只是重建：不做过渡', (tester) async {
    await tester.pumpWidget(host('a', 'node-a'));
    await tester.pumpWidget(host('a', 'node-a2'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('node-a'), findsNothing);
    expect(find.text('node-a2'), findsOneWidget);
  });

  testWidgets('系统关了动画：直接换', (tester) async {
    await tester.pumpWidget(host('a', 'node-a', still: true));
    await tester.pumpWidget(host('b', 'node-b', still: true));
    await tester.pump();
    expect(find.text('node-a'), findsNothing);
    expect(find.text('node-b'), findsOneWidget);
  });

  testWidgets('长的换成短的：退场的那一份不被新的宽度压窄（淡出的这一小段里不重新折行）', (tester) async {
    Widget host2(Object id, String text) => MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [ContentSwap(id: id, child: Text(text))],
          ),
        ),
      ),
    );
    const long = 'a-rather-long-node-name-for-the-band';
    await tester.pumpWidget(host2('a', long));
    final before = tester.getSize(find.text(long));
    await tester.pumpWidget(host2('b', 'b'));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getSize(find.text(long)), before);
    await tester.pumpAndSettle();
  });

  testWidgets('原来折成两行的长名字换成短的：退场的那一份仍是两行那么宽，不伸出这一块', (tester) async {
    Widget host3(Object id, String text) => MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 200,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [ContentSwap(id: id, child: Text(text, maxLines: 2))],
            ),
          ),
        ),
      ),
    );
    const long = 'a rather long node name that needs two lines in the band';
    await tester.pumpWidget(host3('a', long));
    final before = tester.getRect(find.text(long));
    expect(before.width, lessThanOrEqualTo(200));
    await tester.pumpWidget(host3('b', 'b'));
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getRect(find.text(long)), before);
    await tester.pumpAndSettle();
  });

  testWidgets('先淡出再淡入：两份字不叠在一起', (tester) async {
    double shown(String text) => find.text(text).evaluate().isEmpty
        ? 0
        : tester
              .widgetList<FadeTransition>(find.ancestor(of: find.text(text), matching: find.byType(FadeTransition)))
              .first
              .opacity
              .value;
    await tester.pumpWidget(host('a', 'node-a'));
    await tester.pumpWidget(host('b', 'node-b'));
    final seen = <String>{};
    for (var i = 0; i < 30; i++) {
      final (a, b) = (shown('node-a'), shown('node-b'));
      expect(a > 0.01 && b > 0.01, isFalse, reason: '第 $i 帧：旧的 $a，新的 $b');
      if (a > 0.3 && a < 0.7) seen.add('旧的在淡出');
      if (b > 0.3 && b < 0.7) seen.add('新的在淡入');
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(seen, {'旧的在淡出', '新的在淡入'});
    expect(shown('node-b'), 1);
  });

  testWidgets('短的换成长的：新的一份淡入时左右是完整的，只有高度在变', (tester) async {
    final shot = GlobalKey();
    Widget box(Object id, double width, double height) => MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: RepaintBoundary(
          key: shot,
          child: SizedBox(
            width: 400,
            height: 100,
            child: Align(
              alignment: Alignment.topLeft,
              child: ContentSwap(
                id: id,
                child: Container(width: width, height: height, color: const Color(0xFFFF0000)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(box('a', 40, 20));
    await tester.pumpWidget(box('b', 380, 40));
    var checked = 0;
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      final bytes = await tester.runAsync(() async {
        final image = await (shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
        image.dispose();
        return data;
      });
      int alpha(int x, int y) => bytes!.getUint8((y * 400 + x) * 4 + 3);
      if (alpha(10, 5) < 20 || tester.binding.transientCallbackCount == 0) continue;
      // 左边看得见新的那一份时，右边也看得见
      if (alpha(100, 5) > 0) checked++;
      expect(alpha(370, 5), alpha(100, 5), reason: '第 $i 帧：右边被切掉了');
    }
    expect(checked, greaterThan(0), reason: '过渡中量到过');
  });
}
