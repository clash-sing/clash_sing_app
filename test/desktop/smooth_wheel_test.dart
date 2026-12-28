import 'package:clash_sing_app/src/desktop/reduced_motion.dart';
import 'package:clash_sing_app/src/desktop/smooth_wheel.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Binding extends AutomatedTestWidgetsFlutterBinding with SmoothWheel {}

/// Windows 上滚轮一格是走过去的，不是跳过去的。
void main() {
  _Binding();
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);

  late ScrollController scroll;

  Future<void> open(WidgetTester tester, {double at = 1000}) async {
    scroll = ScrollController(initialScrollOffset: at);
    addTearDown(scroll.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: ListView.builder(
          controller: scroll,
          itemExtent: 50,
          itemCount: 200,
          itemBuilder: (context, i) => Text('$i'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> wheel(WidgetTester tester, double dy) =>
      tester.sendEventToBinding(PointerScrollEvent(position: const Offset(400, 300), scrollDelta: Offset(0, dy)));

  /// 一帧一帧走到停下，返回每一帧走了多少。
  Future<List<double>> frames(WidgetTester tester, [int max = 60]) async {
    final steps = <double>[];
    var last = scroll.offset;
    while (steps.length < max && tester.binding.hasScheduledFrame) {
      await tester.pump(const Duration(microseconds: 16667));
      steps.add(scroll.offset - last);
      last = scroll.offset;
    }
    return steps;
  }

  testWidgets('一格分成很多小步走完，正好走到原来会跳到的位置，不过头；走完就不再出帧', (tester) async {
    await open(tester);
    await wheel(tester, 100);
    final steps = await frames(tester);
    expect(scroll.offset, closeTo(1100, 0.001));
    expect(steps.every((d) => d >= 0 && d < 40), isTrue, reason: '$steps');
    expect(steps.first, greaterThan(5), reason: '第一帧就看得到动');
    expect(steps.where((d) => d > 0).length, inInclusiveRange(6, 14), reason: '$steps');
    expect(tester.binding.hasScheduledFrame, isFalse);
  }, variant: windows);

  testWidgets('连着滚：接着现在的速度走，中间不停；总路程一样，停手以后很快停下', (tester) async {
    await open(tester);
    final steps = <double>[];
    for (var i = 0; i < 6; i++) {
      await wheel(tester, 100);
      steps.addAll(await frames(tester, 3)); // 约 50 毫秒一格
    }
    expect(steps.skip(2).every((d) => d > 15), isTrue, reason: '$steps');
    expect((await frames(tester)).length, lessThan(14));
    expect(scroll.offset, closeTo(1600, 0.001));
  }, variant: windows);

  testWidgets('半路往回滚：从现在的位置马上往回走，不先把原来那一格走完', (tester) async {
    await open(tester);
    await wheel(tester, 100);
    await frames(tester, 3);
    final at = scroll.offset;
    await wheel(tester, -100);
    final steps = await frames(tester);
    expect(steps.every((d) => d <= 0), isTrue, reason: '$steps');
    expect(scroll.offset, closeTo(at - 100, 0.001));
  }, variant: windows);

  for (final (how, act) in [
    ('按下鼠标', (WidgetTester tester) async => tester.tapAt(const Offset(400, 300))),
    ('按一个键', (WidgetTester tester) async => tester.sendKeyEvent(LogicalKeyboardKey.f5)),
  ]) {
    testWidgets('半路$how（可能换到了别的页）：剩下的一段不再走；之后再滚照常', (tester) async {
      await open(tester);
      await wheel(tester, 100);
      await frames(tester, 3);
      final at = scroll.offset;
      expect(at, inExclusiveRange(1010, 1090));
      await act(tester);
      await frames(tester);
      expect(scroll.offset, at);
      expect(tester.binding.hasScheduledFrame, isFalse);
      await wheel(tester, 100);
      await frames(tester);
      expect(scroll.offset, closeTo(at + 100, 0.001));
    }, variant: windows);
  }

  testWidgets('触控板、高分辨率滚轮的小步长原样通过', (tester) async {
    await open(tester);
    await wheel(tester, 12);
    expect(scroll.offset, 1012);
    await tester.pumpAndSettle();
    expect(scroll.offset, 1012);
  }, variant: windows);

  testWidgets('系统关了动画：一格直接到位，不滑过去', (tester) async {
    final before = ReducedMotion.instance;
    addTearDown(() => ReducedMotion.instance = before);
    ReducedMotion.instance = ReducedMotion(read: () async => true);
    await ReducedMotion.instance.refresh();
    await open(tester);
    await wheel(tester, 100);
    expect(scroll.offset, 1100);
    await tester.pumpAndSettle();
    expect(scroll.offset, 1100);
  }, variant: windows);

  testWidgets('到头：停在头上，不再出帧', (tester) async {
    await open(tester, at: 30);
    await wheel(tester, -100);
    await frames(tester);
    expect(scroll.offset, 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  }, variant: windows);

  group('列表里还有列表：一次滑动只归起步时的那一个', () {
    late ScrollController outer;
    late ScrollController inner;

    /// 外面的列表：上面空 [gap]，然后是一块 300 高、自己能滚 700 的列表，下面还有很长。鼠标在 (400, 300)。
    Future<void> openNested(WidgetTester tester, {required double gap, required double innerAt}) async {
      outer = scroll = ScrollController();
      inner = ScrollController(initialScrollOffset: innerAt);
      addTearDown(outer.dispose);
      addTearDown(inner.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ListView(
            controller: outer,
            children: [
              SizedBox(height: gap),
              SizedBox(
                height: 300,
                child: ListView(controller: inner, children: const [SizedBox(height: 1000)]),
              ),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('里面的滑到半路到头了：剩下的不接着推外面的；停下以后再滚一格才轮到外面', (tester) async {
      await openNested(tester, gap: 200, innerAt: 650);
      await wheel(tester, 100);
      await frames(tester);
      expect(inner.offset, 700);
      expect(outer.offset, 0);
      await wheel(tester, 100);
      await frames(tester);
      expect(outer.offset, closeTo(100, 0.001));
    }, variant: windows);

    testWidgets('外面的滑着，另一个列表滑到了鼠标下面：剩下的还是外面的', (tester) async {
      await openNested(tester, gap: 330, innerAt: 0);
      await wheel(tester, 100);
      await frames(tester);
      expect(outer.offset, closeTo(100, 0.001));
      expect(inner.offset, 0);
    }, variant: windows);

    testWidgets('滑到一半鼠标移到了另一个列表上再滚：归现在鼠标下面的那一个', (tester) async {
      await openNested(tester, gap: 200, innerAt: 0);
      await wheel(tester, 100);
      await frames(tester, 3);
      await tester.sendEventToBinding(
        const PointerScrollEvent(position: Offset(400, 100), scrollDelta: Offset(0, 100)),
      );
      await frames(tester);
      expect(outer.offset, greaterThanOrEqualTo(100));
    }, variant: windows);
  });

  testWidgets('别的平台照系统的来', (tester) async {
    await open(tester);
    await wheel(tester, 100);
    expect(scroll.offset, 1100);
  }, variant: const TargetPlatformVariant({TargetPlatform.macOS, TargetPlatform.linux, TargetPlatform.android}));
}
