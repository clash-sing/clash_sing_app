import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/home/mobile/status_word.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 主页页头的状态词（圆点加一个词，靠右）。
void main() {
  Widget app(String word, {bool failed = false, bool connected = false}) => MaterialApp(
    home: AnimatedTheme(
      data: appTheme(Brightness.light, connected: connected),
      duration: Motion.tone,
      child: Scaffold(
        body: Align(
          alignment: Alignment.topRight,
          child: StatusWord(word: word, failed: failed),
        ),
      ),
    ),
  );
  final dot = find.byKey(const ValueKey('status-dot'));

  testWidgets('靠起始边排的那一种（桌面侧栏）：圆点和词的起点不动，旧词淡完新词才出现', (tester) async {
    Widget side(String word) => MaterialApp(
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: StatusWord(word: word, failed: false, atStart: true),
        ),
      ),
    );
    double shown(String word) => tester
        .widget<FadeTransition>(find.ancestor(of: find.text(word), matching: find.byType(FadeTransition)).first)
        .opacity
        .value;
    await tester.pumpWidget(side('已连接'));
    final dotX = tester.getTopLeft(dot).dx;
    final wordX = tester.getTopLeft(find.text('已连接')).dx;
    await tester.pumpWidget(side('正在断开'));
    await tester.pump();
    while (find.text('已连接').evaluate().isNotEmpty) {
      expect(tester.getTopLeft(dot).dx, dotX);
      expect([for (final w in ['已连接', '正在断开']) tester.getTopLeft(find.text(w)).dx], everyElement(wordX));
      expect([shown('已连接'), shown('正在断开')], contains(0));
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(shown('正在断开'), 1);
  });

  testWidgets('靠起始边排的那一种（桌面侧栏）：放不下时不缩小，最多折成两行，再写不全的用省略号，鼠标停上去看全文', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
          child: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: StatusWord(word: 'Connection failed', failed: true, maxWidth: 150, atStart: true),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final text = find.text('Connection failed');
    final box = tester.renderObject<RenderBox>(text);
    final painted = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
    expect(painted.height / box.size.height, closeTo(1, 0.001), reason: '字号调大时侧栏的状态词不应被缩小');
    expect(tester.widget<Text>(text).maxLines, 2);
    expect(tester.widget<Text>(text).overflow, TextOverflow.ellipsis);
    expect(tester.getSize(find.byType(StatusWord)).width, lessThanOrEqualTo(150.5));
    expect(tester.widget<FullTextTip>(find.ancestor(of: text, matching: find.byType(FullTextTip))).message,
        'Connection failed');
    expect(tester.takeException(), isNull);
  });

  testWidgets('状态词是 16 号粗体（主页第一眼要回答连没连上），圆点跟着大一点并和字的中心对齐', (tester) async {
    await tester.pumpWidget(app('已连接'));
    await tester.pumpAndSettle();
    final style = tester.widget<Text>(find.text('已连接')).style!;
    expect(style.fontSize, 16);
    expect(style.fontWeight, FontWeight.w700);
    expect(tester.getSize(dot), const Size(9, 9));
    expect(tester.getCenter(dot).dy, closeTo(tester.getCenter(find.byType(StatusWord)).dy, 0.5));
  });

  testWidgets('词变长（3 个字换 4 个字）：圆点不跳，平着移到新位置；右边缘不动', (tester) async {
    await tester.pumpWidget(app('已连接'));
    await tester.pumpAndSettle();
    final x0 = tester.getTopLeft(dot).dx;
    final right = tester.getTopRight(find.byType(StatusWord)).dx;

    await tester.pumpWidget(app('断开连接'));
    await tester.pump();
    // 第一帧：还在原地
    expect(tester.getTopLeft(dot).dx, closeTo(x0, 0.5));
    await tester.pump(const Duration(milliseconds: 100));
    final mid = tester.getTopLeft(dot).dx;
    await tester.pumpAndSettle();
    final x1 = tester.getTopLeft(dot).dx;
    expect(x1, lessThan(x0));
    expect(mid, lessThan(x0));
    expect(mid, greaterThan(x1));
    expect(tester.getTopRight(find.byType(StatusWord)).dx, right);
  });

  testWidgets('词变短（4 个字换 3 个字）：新词从一开始就靠右，不是先偏左再跳回来', (tester) async {
    await tester.pumpWidget(app('断开连接'));
    await tester.pumpAndSettle();
    final right = tester.getTopRight(find.text('断开连接')).dx;
    await tester.pumpWidget(app('未连接'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.getTopRight(find.text('未连接')).dx, closeTo(right, 0.5));
    await tester.pumpAndSettle();
    expect(tester.getTopRight(find.text('未连接')).dx, closeTo(right, 0.5));
    expect(find.text('断开连接'), findsNothing);
  });

  testWidgets('连上时整套配色渐变：圆点的颜色每一帧等于当时主题里的圆点色', (tester) async {
    Color color() => (tester.widget<DecoratedBox>(dot).decoration as BoxDecoration).color!;
    await tester.pumpWidget(app('连接中'));
    await tester.pumpWidget(app('已连接', connected: true));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
      expect(color(), AppTone.of(tester.element(dot)).dot);
    }
    expect(color(), AppTone.resolve(Brightness.light, connected: true).dot);
    await tester.pumpAndSettle();
  });

  testWidgets('失败：圆点渐变成红色', (tester) async {
    Color color() => (tester.widget<DecoratedBox>(dot).decoration as BoxDecoration).color!;
    await tester.pumpWidget(app('未连接'));
    await tester.pumpWidget(app('连接失败', failed: true));
    await tester.pumpAndSettle();
    expect(color(), AppTone.resolve(Brightness.light, connected: false).bad);
  });
}
