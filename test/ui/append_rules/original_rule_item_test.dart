import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/original_rule_item.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('配置自带的规则：列出进程名和进程路径', () {
    final rule = Rule.fromJson({
      'process_name': ['a.exe'],
      'process_path': [r'C:\Tools\b.exe'],
      'outbound': 'direct',
    });
    expect([for (final r in originalRuleRows(rule)) (r.type, r.values.single, r.target)], [
      ('process_name', 'a.exe', 'direct'),
      ('process_path', r'C:\Tools\b.exe', 'direct'),
    ]);
  });

  testWidgets('订阅自带规则的值很多时，展开只排前 80 个，其余写「还有 N 个」', (tester) async {
    final row = OriginalRuleRow(
      type: 'domain_suffix',
      values: [for (var i = 0; i < 500; i++) 'site$i.example.com'],
      target: 'direct',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: OriginalRuleTile(row: row, radius: BorderRadius.zero),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(OriginalRuleTile));
    await tester.pumpAndSettle();

    final l10n = S.of(tester.element(find.byType(OriginalRuleTile)));
    final shown = tester.widget<Text>(find.textContaining('site0.example.com')).data!;
    expect(shown.contains('site79.example.com'), isTrue);
    expect(shown.contains('site80.example.com'), isFalse);
    expect(shown.endsWith(l10n.moreValues(420)), isTrue);
  });
}
