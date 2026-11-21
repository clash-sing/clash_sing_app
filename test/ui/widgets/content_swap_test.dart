import 'package:clash_sing_app/src/ui/widgets/content_swap.dart';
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
}
