import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'web_import_page_tv_harness.dart';

/// 导入失败页的原因里带着订阅里的节点名，没有长度限制：很长时截断，「重试」始终在屏幕里。
void main() {
  Exception rejected(List<String> names) => Exception('Invalid nodes cannot be skipped: example '
      '(skipped: ${names.map((n) => '$n (ss): example').join('; ')})');

  Future<void> expectRetryOnScreen(WidgetTester tester, Object error, Locale locale) async {
    final page = await pumpWebImportTv(tester, textScale: 1.3, locale: locale);
    await page.submit(tester);
    await page.fail(tester, error);
    expect(tester.takeException(), isNull);
    final rect = tester.getRect(find.widgetWithText(TvChip, page.l10n(tester).retry));
    expect(rect.top >= 0 && rect.bottom <= 540, isTrue, reason: '「重试」在屏幕外面：$rect');
  }

  for (final locale in [const Locale('zh'), const Locale('en')]) {
    final longNames = {
      '2000 个汉字': ['节' * 2000],
      '2000 行': ['a\n' * 2000],
      '很多国旗': ['a${'🇯🇵' * 1000}'],
      '三个都很长': ['W' * 2000, 'W' * 2000, 'W' * 2000],
    };
    for (final MapEntry(key: what, value: names) in longNames.entries) {
      testWidgets('${locale.languageCode}，1.3 倍字号，原因里的节点名是$what：「重试」在屏幕里', (tester) async {
        await expectRetryOnScreen(tester, rejected(names), locale);
      });
    }
  }

  testWidgets('正常长度的原因一字不变，不截断', (tester) async {
    await expectRetryOnScreen(tester, rejected(['示例节点 node-a', '示例节点 node-b', '示例节点 node-c']), const Locale('zh'));
    final note = find.text('节点 示例节点 node-a、示例节点 node-b 等 3 个不能用，订阅的配置离不开其中的节点');
    expect(note, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: note, matching: find.byType(RichText)));
    expect(paragraph.didExceedMaxLines, isFalse);
  });
}
