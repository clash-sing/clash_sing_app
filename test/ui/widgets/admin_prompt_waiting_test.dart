import 'package:clash_sing_app/src/ui/widgets/admin_prompt_waiting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final scale in [1.0, 2.0]) {
    testWidgets('折成多行时盾牌对着第一行，跟着字号变大（$scale 倍）', (tester) async {
      const text = '一二三四五六七八九十一二三四五六七八九十一二三四五六七八九十';
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(scale)),
            child: const Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 250, child: AdminPromptWaiting(text)),
            ),
          ),
        ),
      );
      final icon = find.descendant(of: find.byIcon(Icons.shield_outlined), matching: find.byType(RichText));
      final line = 13 * 1.5 * scale;
      final top = tester.getTopLeft(find.text(text)).dy;
      expect(tester.getSize(find.text(text)).height, greaterThan(line * 1.5), reason: '要折行才测得出来');
      expect(tester.getCenter(icon).dy, moreOrLessEquals(top + line / 2, epsilon: 1));
      expect(tester.getSize(icon).height, 18 * scale);
    });
  }
}
