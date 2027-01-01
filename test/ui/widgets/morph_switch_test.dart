import 'package:clash_sing_app/src/ui/widgets/morph_switch.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 同一页的两种版式之间换：旧的淡出，新的淡入。
void main() {
  Widget page(bool second, {bool still = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still, size: const Size(400, 400)),
      child: Scaffold(
        body: MorphSwitch(
          stateKey: second,
          child: second
              ? const Align(alignment: Alignment.topLeft, child: Text('only-b'))
              : const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(key: ValueKey('mark'), width: 40, height: 40),
                      Text('only-a'),
                    ],
                  ),
                ),
        ),
      ),
    ),
  );

  /// 一小步一小步地走（像真的一帧一帧那样）。
  Future<void> step(WidgetTester tester, int ms) async {
    for (var t = 0; t < ms; t += 10) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }

  double markWidth(WidgetTester tester) => tester.getRect(find.byKey(const ValueKey('mark'))).width;

  double opacityOf(WidgetTester tester, String text) => tester
      .widget<FadeTransition>(find.ancestor(of: find.text(text), matching: find.byType(FadeTransition)).first)
      .opacity
      .value;

  testWidgets('旧的淡出，新的随后淡入；没有缩放；结束后只剩新的', (tester) async {
    await tester.pumpWidget(page(false));
    expect(markWidth(tester), 40);
    await tester.pumpWidget(page(true));
    await tester.pump();
    await step(tester, 150);
    expect(find.text('only-a'), findsOneWidget);
    expect(find.text('only-b'), findsOneWidget);
    expect(markWidth(tester), 40);
    expect(opacityOf(tester, 'only-a'), lessThan(1));
    await tester.pumpAndSettle();
    expect(find.text('only-a'), findsNothing);
    expect(opacityOf(tester, 'only-b'), 1);
  });

  testWidgets('旧的淡完了新的才出现：任何一帧都不会两份叠着看得见', (tester) async {
    await tester.pumpWidget(page(false));
    await tester.pumpWidget(page(true));
    await tester.pump();
    while (find.text('only-a').evaluate().isNotEmpty) {
      final both = [opacityOf(tester, 'only-a'), opacityOf(tester, 'only-b')];
      expect(both, contains(0));
      await step(tester, 10);
    }
    expect(opacityOf(tester, 'only-b'), 1);
  });

  testWidgets('还没换完又换：正在淡入的那一份从当时的深浅往下淡，不会先闪成完全不透明', (tester) async {
    await tester.pumpWidget(page(false));
    await tester.pumpWidget(page(true));
    await tester.pump();
    while (opacityOf(tester, 'only-b') < 0.2) {
      await step(tester, 10);
    }
    final before = opacityOf(tester, 'only-b');
    expect(before, lessThan(0.9));
    await tester.pumpWidget(page(false));
    expect(opacityOf(tester, 'only-b'), closeTo(before, 0.001));
    var last = before;
    while (find.text('only-b').evaluate().isNotEmpty) {
      expect(opacityOf(tester, 'only-b'), lessThanOrEqualTo(last));
      last = opacityOf(tester, 'only-b');
      await step(tester, 10);
    }
    await tester.pumpAndSettle();
    // 换完以后再换一次：又是从完全不透明开始
    await tester.pumpWidget(page(true));
    expect(opacityOf(tester, 'only-a'), 1);
    await tester.pumpAndSettle();
  });

  testWidgets('新的还没露出来就又换：看得见的那一份接着往下淡，不整块空白', (tester) async {
    // 按画的先后：新的一份，离场的一份（途中同一段文字可能有两份，按文字分不开）
    List<double> opacities() => [
      for (final fade in tester.widgetList<FadeTransition>(
        find.descendant(of: find.byType(MorphSwitch), matching: find.byType(FadeTransition)),
      ))
        fade.opacity.value,
    ];
    await tester.pumpWidget(page(false));
    await tester.pumpWidget(page(true));
    await tester.pump();
    await step(tester, 80);
    var last = opacities().last;
    expect(opacities().first, 0);
    expect(last, inExclusiveRange(0, 1));

    // 换回去，走一小段，再换过来：两次都在新的一份露出来之前
    for (final second in [false, true]) {
      await tester.pumpWidget(page(second));
      expect(opacities().first, 0);
      expect(opacities().last, closeTo(last, 0.001), reason: '又换的那一刻，看得见的那一份不见了');
      await step(tester, 60);
      expect(opacities().first, 0);
      expect(opacities().last, inExclusiveRange(0, last));
      last = opacities().last;
    }
    expect(find.text('only-a'), findsOneWidget);
    while (opacities().length > 1) {
      expect(opacities().last, lessThanOrEqualTo(last));
      last = opacities().last;
      await step(tester, 10);
    }
    expect(find.text('only-a'), findsNothing);
    expect(find.text('only-b'), findsOneWidget);
    expect(opacities(), [1]);
  });

  testWidgets('离场的那一份是原来的那一份（不重建：滚动位置、里面的状态都还在）', (tester) async {
    var inits = 0;
    Widget probe(bool second) => MaterialApp(
      home: Scaffold(
        body: MorphSwitch(
          stateKey: second,
          child: second ? const Text('next') : _Counted(onInit: () => inits++),
        ),
      ),
    );
    await tester.pumpWidget(probe(false));
    expect(inits, 1);
    await tester.pumpWidget(probe(true));
    await tester.pump();
    await step(tester, 100);
    expect(find.byType(_Counted), findsOneWidget);
    expect(inits, 1);
    await tester.pumpAndSettle();
    expect(find.byType(_Counted), findsNothing);
  });

  testWidgets('新的一份还看不见的时候不接点击', (tester) async {
    var taps = 0;
    Widget probe(bool second) => MaterialApp(
      home: Scaffold(
        body: MorphSwitch(
          stateKey: second,
          child: second
              ? GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => taps++,
                  child: const SizedBox.expand(),
                )
              : const SizedBox.expand(),
        ),
      ),
    );
    await tester.pumpWidget(probe(false));
    await tester.pumpWidget(probe(true));
    await tester.pump();
    await step(tester, 40);
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 0);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 1);
  });

  testWidgets('画面卡住的那一段不算进过渡：卡完以后接着从原处走，不是一下子跳到头', (tester) async {
    await tester.pumpWidget(page(false));
    await tester.pumpWidget(page(true));
    await tester.pump();
    await step(tester, 50);
    // 一帧隔了 900 毫秒才来（界面线程被别的事占住了）
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('only-a'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('only-a'), findsNothing);
  });

  testWidgets('途中再换回去：不卡住，最后停在最后要的那一种', (tester) async {
    await tester.pumpWidget(page(false));
    await tester.pumpWidget(page(true));
    await tester.pump();
    await step(tester, 150);
    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
    expect(find.text('only-a'), findsOneWidget);
    expect(find.text('only-b'), findsNothing);
    expect(markWidth(tester), 40);
    expect(tester.takeException(), isNull);
  });

  testWidgets('过渡途中被移除：不报错', (tester) async {
    await tester.pumpWidget(page(false));
    await tester.pumpWidget(page(true));
    await step(tester, 100);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('系统关了动画：直接换，没有过渡', (tester) async {
    await tester.pumpWidget(page(false, still: true));
    await tester.pumpWidget(page(true, still: true));
    await tester.pump();
    expect(find.text('only-a'), findsNothing);
    expect(find.text('only-b'), findsOneWidget);
  });

  testWidgets('标记没变、只是内容重建：不做过渡', (tester) async {
    await tester.pumpWidget(page(false));
    await tester.pumpWidget(page(false));
    await step(tester, 50);
    expect(markWidth(tester), 40);
    expect(opacityOf(tester, 'only-a'), 1);
  });
}

class _Counted extends StatefulWidget {
  const _Counted({required this.onInit});

  final VoidCallback onInit;

  @override
  State<_Counted> createState() => _CountedState();
}

class _CountedState extends State<_Counted> {
  @override
  void initState() {
    super.initState();
    widget.onInit();
  }

  @override
  Widget build(BuildContext context) => const Text('first');
}
