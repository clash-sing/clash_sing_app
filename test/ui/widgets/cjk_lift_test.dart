import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 色块里居中的一行字含汉字时，挪到墨迹落在色块正中。挪多少按这一行实际的行框算：
/// 行框由系统的中文字体决定，各机型不一样，写死一个比例只在量过的那台机器上是对的。
void main() {
  group('按行框算上提多少', () {
    test('行框中心比墨迹中心高多少，就上提多少', () {
      // 14 号字、行高 20、基线在 16：行框中心在基线上方 6，墨迹中心在基线上方 0.35 × 14 = 4.9
      expect(CjkLift.liftFor(baseline: 16, lineHeight: 20, fontSize: 14), closeTo(16 - 10 - CjkLift.inkCenter * 14, 0.001));
    });

    test('行框中心只比墨迹中心高一点：上提一点；比墨迹中心低：往下放', () {
      // 13 号字、行高 16、基线在 13：行框中心在基线上方 5，墨迹中心在基线上方 0.35 × 13 = 4.55
      expect(CjkLift.liftFor(baseline: 13, lineHeight: 16, fontSize: 13), closeTo(13 - 8 - CjkLift.inkCenter * 13, 0.001));
      expect(CjkLift.liftFor(baseline: 10, lineHeight: 14, fontSize: 14), closeTo(10 - 7 - CjkLift.inkCenter * 14, 0.001));
    });
  });

  Future<double> liftOf(WidgetTester tester, Widget child, String text, {double scale = 1}) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(scale)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(child: child),
        ),
      ),
    );
    final box = tester.getCenter(find.byType(CjkLift)).dy;
    return box - tester.getCenter(find.text(text)).dy;
  }

  Widget lifted(String text, double size, {double? height}) => CjkLift(
    text: text,
    fontSize: size,
    child: Text(text, style: TextStyle(fontSize: size, height: height)),
  );

  // 测试字体的行框：基线在 0.75 个字号处，行高 1 个字号（行高写死时按比例放大）
  testWidgets('含汉字：按这一行的行框挪；占的位置不变', (tester) async {
    expect(await liftOf(tester, lifted('测速', 20), '测速'), closeTo((0.75 - 0.5 - CjkLift.inkCenter) * 20, 0.01));
    expect(await liftOf(tester, lifted('🚀 节点选择', 20), '🚀 节点选择'), closeTo((0.75 - 0.5 - CjkLift.inkCenter) * 20, 0.01));
    expect(tester.getSize(find.byType(CjkLift)), tester.getSize(find.text('🚀 节点选择')));
  });

  testWidgets('系统字号放大：挪的距离跟着放大', (tester) async {
    expect(await liftOf(tester, lifted('测速', 20), '测速', scale: 2), closeTo((0.75 - 0.5 - CjkLift.inkCenter) * 40, 0.01));
  });

  testWidgets('行高写死（height）：行框变了，挪的距离跟着变', (tester) async {
    // 行高 2 倍：基线在 1.5 个字号处，行框高 2 个字号
    expect(await liftOf(tester, lifted('测速', 20, height: 2), '测速'), closeTo((1.5 - 1 - CjkLift.inkCenter) * 20, 0.01));
  });

  testWidgets('只有拉丁字母、数字：不动', (tester) async {
    expect(await liftOf(tester, lifted('Test', 13), 'Test'), 0);
    expect(await liftOf(tester, lifted('103', 13), '103'), 0);
  });

  testWidgets('里面不是一个 Text（量不了行框）：按给的比例上提', (tester) async {
    final lift = await liftOf(
      tester,
      const CjkLift(text: '测速', fontSize: 10, ratio: 0.1, child: SizedBox(child: Text('测速', style: TextStyle(fontSize: 10)))),
      '测速',
    );
    expect(lift, closeTo(1, 0.01));
  });

  // 原来这两种没有挪：几选一的格子、添加订阅页的三块里，汉字比色块中心低
  testWidgets('几选一的格子（FitLabel）、图标加字的块（FitIconLabel）：含汉字的那行字也挪，图标不动', (tester) async {
    Future<void> pump(Widget child) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: SizedBox(width: 200, height: 60, child: child)),
      ),
    );
    await pump(const FitLabel('规则', style: TextStyle(fontSize: 20)));
    final expected = -(0.75 - 0.5 - CjkLift.inkCenter) * 20;
    expect(tester.getCenter(find.text('规则')).dy - tester.getCenter(find.byType(FitLabel)).dy, closeTo(expected, 0.01));
    await pump(const FitLabel('Rule', style: TextStyle(fontSize: 20)));
    expect(tester.getCenter(find.text('Rule')).dy, closeTo(tester.getCenter(find.byType(FitLabel)).dy, 0.01));

    await pump(const FitIconLabel(icon: CsIcons.contentPaste, label: '粘贴', color: Color(0xFF000000)));
    final box = tester.getCenter(find.byType(FitIconLabel)).dy;
    expect(tester.getCenter(find.byIcon(CsIcons.contentPaste)).dy, closeTo(box, 0.01));
    expect(tester.getCenter(find.text('粘贴')).dy - box, closeTo(-(0.75 - 0.5 - CjkLift.inkCenter) * 13, 0.01));
  });
}
