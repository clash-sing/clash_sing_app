import 'package:clash_sing_app/src/ui/subs/tv/web_import_page_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'web_import_page_tv_harness.dart';

/// 导入失败页的原因里带着订阅里的节点名，没有长度限制：很长时截断，字号放得很大时自己滚动，
/// 「重试」始终在屏幕里。成功页、超时页没有长的字，字号放大时按钮也要在屏幕里。
void main() {
  Exception rejected(List<String> names) => Exception('Invalid nodes cannot be skipped: example '
      '(skipped: ${names.map((n) => '$n (ss): example').join('; ')})');

  /// 唯一的那颗按钮写着 [label]，整个在屏幕里，拿着焦点
  Future<void> expectButtonOnScreen(WidgetTester tester, String label) async {
    await tester.pump();
    expect(tester.takeException(), isNull);
    final button = find.widgetWithText(TvChip, label);
    final rect = tester.getRect(button);
    expect(rect.top >= 0 && rect.bottom <= 540, isTrue, reason: '「$label」在屏幕外面：$rect');
    expect(Focus.of(tester.element(find.text(label))).hasPrimaryFocus, isTrue, reason: '焦点不在「$label」上');
  }

  Future<WebImportTvHarness> expectRetryOnScreen(
    WidgetTester tester,
    Object error,
    Locale locale, {
    double textScale = 1.3,
  }) async {
    final page = await pumpWebImportTv(tester, textScale: textScale, locale: locale);
    await page.submit(tester);
    await page.fail(tester, error);
    await expectButtonOnScreen(tester, page.l10n(tester).retry);
    return page;
  }

  for (final locale in [const Locale('zh'), const Locale('en')]) {
    final longNames = {
      '2000 个汉字': ['节' * 2000],
      '2000 行': ['a\n' * 2000],
      '很多国旗': ['a${'🇯🇵' * 1000}'],
      '三个都很长': ['W' * 2000, 'W' * 2000, 'W' * 2000],
      '200 个字母': ['node-' * 40],
    };
    for (final MapEntry(key: what, value: names) in longNames.entries) {
      for (final scale in [1.3, 2.0]) {
        testWidgets('${locale.languageCode}，$scale 倍字号，原因里的节点名是$what：「重试」在屏幕里', (tester) async {
          await expectRetryOnScreen(tester, rejected(names), locale, textScale: scale);
        });
      }
    }

    testWidgets('${locale.languageCode}，2.0 倍字号，导入成功、跳过了节点：「完成」在屏幕里', (tester) async {
      final page = await pumpWebImportTv(tester, textScale: 2, locale: locale);
      await page.submit(tester);
      await page.succeed(tester, skipped: 12);
      await expectButtonOnScreen(tester, page.l10n(tester).tvImportDone);
      // 几秒后自动返回的计时器走完
      await tester.pumpAndSettle(const Duration(seconds: 1));
    });

    testWidgets('${locale.languageCode}，2.0 倍字号，等待超时：「重试」在屏幕里', (tester) async {
      final page = await pumpWebImportTv(tester, textScale: 2, locale: locale);
      for (var i = 0; i < 400 && find.text(page.l10n(tester).webImportTimeout).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      await expectButtonOnScreen(tester, page.l10n(tester).retry);
    });
  }

  testWidgets('2.0 倍字号，原因放不下：按 ↑ 到原因上，↓ 滚到底再按 ↓ 回到「重试」', (tester) async {
    final page = await expectRetryOnScreen(tester, rejected(['node-' * 40]), const Locale('en'), textScale: 2);
    final retry = Focus.of(tester.element(find.text(page.l10n(tester).retry)));
    final reason = find.descendant(of: find.byType(WebImportPageTv), matching: find.byType(Scrollable)).first;
    final position = tester.state<ScrollableState>(reason).position;
    expect(position.maxScrollExtent, greaterThan(0));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pump();
    expect(retry.hasPrimaryFocus, isFalse);
    for (var i = 0; i < 20 && !retry.hasPrimaryFocus; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
    }
    expect(position.pixels, position.maxScrollExtent);
    expect(retry.hasPrimaryFocus, isTrue);
  });

  testWidgets('正常长度的原因不截断，后面说要联系服务商', (tester) async {
    await expectRetryOnScreen(tester, rejected(['示例节点 node-a', '示例节点 node-b', '示例节点 node-c']), const Locale('zh'));
    final note = find.text('节点 示例节点 node-a、示例节点 node-b 等 3 个配置有错或不支持，请联系服务商');
    expect(note, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(find.descendant(of: note, matching: find.byType(RichText)));
    expect(paragraph.didExceedMaxLines, isFalse);
  });
}
