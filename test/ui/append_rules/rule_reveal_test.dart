import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/original_rule_item.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/user_rule_item.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 在屏幕最下面点开一条规则：展开出来的部分要自己滚进屏幕里，不能停在屏幕外面等人去找。
void main() {
  Future<void> pump(WidgetTester tester, Widget last) => tester.pumpWidget(
    MaterialApp(
      theme: lightTheme,
      localizationsDelegates: S.localizationsDelegates,
      supportedLocales: S.supportedLocales,
      home: Scaffold(
        body: ListView(
          children: [
            // 把被测的那一块推到屏幕最下面，只露出上半截
            SizedBox(height: tester.view.physicalSize.height / tester.view.devicePixelRatio - 60),
            last,
            const SizedBox(height: 400),
          ],
        ),
      ),
    ),
  );

  testWidgets('自己加的规则：展开后「删除」在屏幕里', (tester) async {
    await pump(
      tester,
      UserRuleTile(
        entry: const AppendRuleEntry(id: 1, position: 0, target: 'direct', ruleType: 'domain_suffix', value: 'example.com'),
        radius: BorderRadius.zero,
        onTarget: (_) {},
        onDelete: () {},
      ),
    );
    await tester.tap(find.text('example.com'));
    await tester.pumpAndSettle();
    final screen = tester.getRect(find.byType(ListView));
    expect(tester.getRect(find.byKey(const ValueKey('rule-delete'))).bottom, lessThanOrEqualTo(screen.bottom + 1)); // 滚动停下时允许不到 1 像素的误差
  });

  testWidgets('订阅自带的规则：展开后最后一个值在屏幕里', (tester) async {
    await pump(
      tester,
      OriginalRuleTile(
        row: OriginalRuleRow(type: 'domain_suffix', values: [for (var i = 0; i < 6; i++) 'site$i.example.com'], target: 'direct'),
        radius: BorderRadius.zero,
      ),
    );
    await tester.tap(find.byType(OriginalRuleTile));
    await tester.pumpAndSettle();
    final screen = tester.getRect(find.byType(ListView));
    expect(tester.getRect(find.byType(OriginalRuleTile)).bottom, lessThanOrEqualTo(screen.bottom + 1)); // 滚动停下时允许不到 1 像素的误差
  });

  // 收起是展开的倒放：内容留到收完才撤掉。不能内容先消失、露出一块空白、再合上
  testWidgets('自己加的规则：点收起后「删除」还在，高度收完才撤掉', (tester) async {
    await pump(
      tester,
      UserRuleTile(
        entry: const AppendRuleEntry(id: 1, position: 0, target: 'direct', ruleType: 'domain_suffix', value: 'example.com'),
        radius: BorderRadius.zero,
        onTarget: (_) {},
        onDelete: () {},
      ),
    );
    await tester.tap(find.text('example.com'));
    await tester.pumpAndSettle();
    final open = tester.getSize(find.byType(UserRuleTile)).height;
    final delete = find.byKey(const ValueKey('rule-delete'));
    expect(delete, findsOneWidget);

    await tester.tap(find.text('example.com'));
    await tester.pump();
    expect(delete, findsOneWidget);
    await tester.pump(const Duration(milliseconds: 140));
    expect(delete, findsOneWidget);
    expect(tester.getSize(find.byType(UserRuleTile)).height, lessThan(open));
    await tester.pumpAndSettle();
    expect(delete, findsNothing);
  });

  testWidgets('订阅自带的规则：点收起后展开的那些值还在，收完才换回一行摘要', (tester) async {
    await pump(
      tester,
      OriginalRuleTile(
        row: OriginalRuleRow(type: 'domain_suffix', values: [for (var i = 0; i < 6; i++) 'site$i.example.com'], target: 'direct'),
        radius: BorderRadius.zero,
      ),
    );
    final expanded = find.textContaining('site5.example.com');
    expect(expanded, findsNothing);
    await tester.tap(find.byType(OriginalRuleTile));
    await tester.pumpAndSettle();
    expect(expanded, findsOneWidget);
    final open = tester.getSize(find.byType(OriginalRuleTile)).height;

    await tester.tap(find.byType(OriginalRuleTile));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 140));
    expect(expanded, findsOneWidget);
    expect(tester.getSize(find.byType(OriginalRuleTile)).height, lessThan(open));
    await tester.pumpAndSettle();
    expect(expanded, findsNothing);
    // 收起后的高度和一开始一样
    expect(tester.getSize(find.byType(OriginalRuleTile)).height, lessThan(open / 2));
  });
}
