import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 主框架几处问题的回归测试。
void main() {
  decisionTests();
  scaleTests();
  Widget app(Widget child) => MaterialApp(
    theme: lightTheme,
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('底部留白：只有在手机主框架里才给悬浮栏留位置', (tester) async {
    var inShell = -1.0, outside = -1.0;
    await tester.pumpWidget(
      app(
        Column(
          children: [
            Builder(builder: (c) => Text('${outside = barClearanceOf(c)}')),
            MobileShellScope(child: Builder(builder: (c) => Text('${inShell = barClearanceOf(c)}'))),
          ],
        ),
      ),
    );
    expect(inShell, kBarClearance);
    expect(outside, lessThan(kBarClearance));
  });

  group('SlideStrip 的选中胶囊', () {
    const labels = ['主页', '节点列表', '订阅', '规则'];
    Widget strip(int selected, {double width = 320}) => app(
      SizedBox(
        width: width,
        child: SlideStrip(
          count: labels.length,
          selected: selected,
          spaceBetween: true,
          onSelect: (_) {},
          itemBuilder: (context, i, sel) =>
              Padding(padding: const EdgeInsets.all(10), child: Text(labels[i], key: ValueKey('item-$i'))),
        ),
      ),
    );
    double capsuleLeft(WidgetTester t) => t.getTopLeft(find.byKey(const ValueKey('slide-capsule'))).dx;
    double itemLeft(WidgetTester t, int i) => t.getTopLeft(find.byKey(ValueKey('item-$i'))).dx - 10;

    testWidgets('上一段滑动没走完就换下一项：停下时胶囊仍然对准选中项', (tester) async {
      await tester.pumpWidget(strip(0));
      await tester.pumpAndSettle();
      await tester.pumpWidget(strip(1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(strip(3));
      await tester.pumpAndSettle();
      expect(capsuleLeft(tester), moreOrLessEquals(itemLeft(tester, 3), epsilon: 0.5));
    });

    testWidgets('滑动途中因为别的原因重建：停下时胶囊仍然对准选中项', (tester) async {
      await tester.pumpWidget(strip(0));
      await tester.pumpAndSettle();
      await tester.pumpWidget(strip(2));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(strip(2));
      await tester.pumpAndSettle();
      expect(capsuleLeft(tester), moreOrLessEquals(itemLeft(tester, 2), epsilon: 0.5));
    });

    testWidgets('宽度变了：胶囊跟着选中项走', (tester) async {
      await tester.pumpWidget(strip(3));
      await tester.pumpAndSettle();
      await tester.pumpWidget(strip(3, width: 480));
      await tester.pumpAndSettle();
      expect(capsuleLeft(tester), moreOrLessEquals(itemLeft(tester, 3), epsilon: 0.5));
    });
  });

  testWidgets('拼块能用键盘操作：Tab 聚焦，回车触发', (tester) async {
    var taps = 0;
    await tester.pumpWidget(app(Pressable(onTap: () => taps++, child: const Text('块'))));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(taps, 1);
  });
}

/// 延迟分档是 150 / 400；主页要看得到当前订阅更新失败。
void decisionTests() {
  Widget app(Widget child) => MaterialApp(
    theme: lightTheme,
    locale: const Locale('zh'),
    localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: S.supportedLocales,
    home: Scaffold(body: Center(child: child)),
  );
  final tone = lightTheme.extension<AppTone>()!;

  Color? colorOf(WidgetTester tester, String number) {
    final rich = tester.widget<RichText>(find.textContaining(number, findRichText: true).first);
    Color? found;
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == number) found = span.style?.color ?? rich.text.style?.color;
      return true;
    });
    return found ?? rich.text.style?.color;
  }

  testWidgets('延迟分档：低于 150 快，低于 400 中，其余慢', (tester) async {
    await tester.pumpWidget(
      app(
        const Column(
          children: [
            LatencyText(delay: 149, tested: true),
            LatencyText(delay: 150, tested: true),
            LatencyText(delay: 399, tested: true),
            LatencyText(delay: 400, tested: true),
          ],
        ),
      ),
    );
    expect(colorOf(tester, '149'), tone.fast);
    expect(colorOf(tester, '150'), tone.medium);
    expect(colorOf(tester, '399'), tone.medium);
    expect(colorOf(tester, '400'), tone.slow);
  });

  testWidgets('订阅更新失败：写「更新失败」；更新中转圈；成功时什么都不显示', (tester) async {
    await tester.pumpWidget(app(const SyncNote(status: SyncStatus.error)));
    expect(find.text('更新失败'), findsOneWidget);
    await tester.pumpWidget(app(const SyncNote(status: SyncStatus.loading)));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('更新失败'), findsNothing);
    await tester.pumpWidget(app(const SyncNote(status: SyncStatus.success)));
    expect(find.text('更新失败'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}

/// 设计稿按 340 宽画；真机更宽时整套界面等比放大，比例才和稿子一致。
void scaleTests() {
  test('设计比例：窄于 340 不缩小，340～425 等比放大，到 480 封顶 1.25', () {
    expect(designScaleFor(320), 1.0);
    expect(designScaleFor(340), 1.0);
    expect(designScaleFor(411), closeTo(411 / 340, 1e-9));
    expect(designScaleFor(480), 1.25);
  });

  test('设计比例：480 到 600 逐步回到 1，小平板不是放大的手机布局', () {
    expect(designScaleFor(540), closeTo(1.125, 1e-9));
    expect(designScaleFor(600), 1.0);
    expect(designScaleFor(700), 1.0);
  });

  test('设计比例跟随系统「显示大小」：比例按出厂密度下的屏宽算，调大显示时界面跟着变大', () {
    // 出厂密度下屏宽 411；用户把显示调大，屏宽变成 380
    expect(designScaleFor(380, defaultWidth: 411), closeTo(411 / 340, 1e-9));
    // 调小显示（屏宽变成 480）：比例不变，页面多出地方放内容
    expect(designScaleFor(480, defaultWidth: 411), closeTo(411 / 340, 1e-9));
    // 调得很大（屏宽 330）：比例收一点，页面的逻辑宽度不低于 300，不挤坏布局
    expect(designScaleFor(330, defaultWidth: 411), closeTo(1.1, 1e-9));
    // 不知道出厂密度时和以前一样
    expect(designScaleFor(380), closeTo(380 / 340, 1e-9));
  });

  testWidgets('DesignScale 用出厂密度算比例：调大显示后页面的逻辑宽度变小', (tester) async {
    late double w;
    await tester.pumpWidget(
      MediaQuery(
        // 现在的密度 3.0、屏宽 380；出厂密度 2.775 时屏宽是 380 × 3 / 2.775 ≈ 410.8
        data: const MediaQueryData(size: Size(380, 820), devicePixelRatio: 3.0),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: DesignScale(
            stableDevicePixelRatio: 2.775,
            child: Builder(builder: (c) { w = MediaQuery.sizeOf(c).width; return const SizedBox.expand(); }),
          ),
        ),
      ),
    );
    expect(w, closeTo(380 / (410.81 / 340), 0.1));
    expect(w, lessThan(340));
  });

  testWidgets('600 到 720 宽（小平板竖屏、折叠屏内屏）：页面内容最宽 600、居中；弹出层的遮罩仍盖满整屏', (tester) async {
    Future<Rect> contentAt(double screenWidth) async {
      tester.view.physicalSize = Size(screenWidth, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: const Scaffold(body: MobileContent(child: SizedBox.expand(key: ValueKey('content')))),
        ),
      );
      return tester.getRect(find.byKey(const ValueKey('content')));
    }

    expect(await contentAt(680), const Rect.fromLTWH(40, 0, 600, 900));
    expect((await contentAt(411)).width, 411);
    // 宽窗口（桌面）下整窗的二级页面同样限宽居中；桌面主框架里的页面由框架自己限宽
    expect(await contentAt(900), const Rect.fromLTWH(150, 0, 600, 900));

    // 弹出底部面板：遮罩盖满整屏（两侧也变暗，点两侧也能关）
    await contentAt(680);
    showModalBottomSheet<void>(
      context: tester.element(find.byKey(const ValueKey('content'))),
      builder: (_) => const SizedBox(height: 100),
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(ModalBarrier).last).width, 680);
  });

  testWidgets('页面底部的按钮条用 MobileContent 时只占自己的高度，不盖住页面主体', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: const Scaffold(
          body: SizedBox.expand(key: ValueKey('body')),
          bottomNavigationBar: MobileContent(shrinkHeight: true, child: SizedBox(key: ValueKey('bar'), height: 60)),
        ),
      ),
    );
    expect(tester.getSize(find.byKey(const ValueKey('bar'))).height, 60);
    expect(tester.getSize(find.byKey(const ValueKey('body'))).height, greaterThan(400));
  });

  test('出厂密度可疑时不采用：算出来的出厂屏宽比设计宽度还窄、而现在的屏宽不窄，按现在的屏宽算', () {
    // 可切分辨率的机型：出厂密度对应原生分辨率，换算出的「出厂屏宽」会偏小
    expect(designScaleFor(411, defaultWidth: 308), closeTo(411 / 340, 1e-9));
  });

  test('设计比例：横屏（高度不到 480）不放大，不再压缩本来就矮的内容区', () {
    expect(designScaleFor(680, height: 360), 1.0);
    expect(designScaleFor(411, height: 890), closeTo(411 / 340, 1e-9));
  });

  test('二级页面的转场用框架的预测性返回；不用快照，底部栏的退场才看得见', () {
    final builder = lightTheme.pageTransitionsTheme.builders[TargetPlatform.android];
    expect(builder, isA<PredictiveBackPageTransitionsBuilder>());
    expect((builder! as PredictiveBackPageTransitionsBuilder).allowSnapshotting, isFalse);
  });

  testWidgets('设计比例跨过 1 时不换树形：旋转屏幕不丢页面状态', (tester) async {
    Widget at(Size screen) => MediaQuery(
      data: MediaQueryData(size: screen),
      child: const Directionality(
        textDirection: TextDirection.ltr,
        child: DesignScale(child: _Counter()),
      ),
    );
    await tester.pumpWidget(at(const Size(411, 890)));
    await tester.tap(find.byType(_Counter));
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    // 横屏：比例回到 1
    await tester.pumpWidget(at(const Size(680, 360)));
    expect(find.text('1'), findsOneWidget);
  });

  testWidgets('手机宽度下，页面拿到的逻辑宽度是屏宽除以比例；宽屏不动', (tester) async {
    Future<double> seenWidth(Size screen) async {
      late double w;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: screen, padding: const EdgeInsets.only(top: 24)),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: DesignScale(child: Builder(builder: (c) { w = MediaQuery.sizeOf(c).width; return const SizedBox.expand(); })),
          ),
        ),
      );
      return w;
    }
    expect(await seenWidth(const Size(411, 900)), closeTo(340, 0.01));
    expect(await seenWidth(const Size(900, 411)), 900);
    expect(await seenWidth(const Size(680, 360)), 680);
  });
}

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int n = 0;

  @override
  Widget build(BuildContext context) =>
      GestureDetector(onTap: () => setState(() => n++), child: SizedBox.expand(child: Text('$n')));
}
