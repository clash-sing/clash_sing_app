import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('带淡入的展开：高度没露出一半以前字还看不见，不会看清楚了却被切着；收起时先淡掉再合上', (tester) async {
    const full = 70.0;
    Widget at(bool open) => MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: Unfold(open: open, fade: true, child: const SizedBox(width: 100, height: full)),
      ),
    );
    final fade = find.descendant(of: find.byType(Unfold), matching: find.byType(FadeTransition));
    double opacity() => tester.widget<FadeTransition>(fade).opacity.value;
    double shown() => tester.getSize(find.byType(ClipRect).last).height / full;

    Future<void> check(Duration length) async {
      var between = 0;
      for (var t = 0; t < length.inMilliseconds; t += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        if (fade.evaluate().isEmpty) break;
        if (shown() < 0.5) expect(opacity(), 0, reason: '$t ms，露出 ${shown()}');
        if (opacity() > 0 && opacity() < 1) between++;
      }
      expect(between, greaterThan(2), reason: '应当是渐变');
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(at(false));
    await tester.pumpWidget(at(true));
    await check(Motion.open);
    expect(opacity(), 1);
    await tester.pumpWidget(at(false));
    await check(Motion.close);
    expect(fade, findsNothing);
  });
}
