import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/home/mobile/status_word.dart';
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
