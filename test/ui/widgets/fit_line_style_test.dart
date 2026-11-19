import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// `fitLineStyle`：缩到一行之后真的放得下（字距不随字号缩，要算进去）。
void main() {
  testWidgets('带字距的长标题：缩小之后量出来不超过可用宽度，不会缩了还被截断', (tester) async {
    const text = '允许不安全连接（全局默认）一';
    const style = TextStyle(fontSize: 19, letterSpacing: 0.5, fontWeight: FontWeight.w800);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      ),
    );
    double widthOf(TextStyle s) {
      final p = TextPainter(text: TextSpan(text: text, style: s), textDirection: TextDirection.ltr, maxLines: 1)..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    final natural = widthOf(style);
    for (final ratio in [0.98, 0.95, 0.92, 0.9, 0.87]) {
      final maxWidth = natural * ratio;
      final (fitted, lines) = fitLineStyle(context, text, style, maxWidth);
      expect(lines, 1);
      expect(fitted.fontSize!, lessThan(19));
      expect(widthOf(fitted), lessThanOrEqualTo(maxWidth), reason: '比例 $ratio');
    }
  });
}
