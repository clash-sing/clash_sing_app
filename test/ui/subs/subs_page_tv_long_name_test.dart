import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:material_ui/material_ui.dart';

import 'subs_page_tv_harness.dart';

/// 删除确认框的标题带着订阅名。名字是外部给的，没有长度限制：很长时截断，两颗按钮始终在屏幕里，
/// 下面那句说明也在。
void main() {
  Future<void> openDialog(WidgetTester tester, String name, Locale locale, {double textScale = 1.3}) async {
    await pumpSubsTv(
      tester,
      ids: [1],
      currentId: 1,
      names: {1: name},
      textScale: textScale,
      locale: locale,
      theme: tvLightTheme,
    );
    await press(tester, LogicalKeyboardKey.arrowRight);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.select);
    expect(find.byType(AlertDialog), findsOneWidget);
  }

  String message(WidgetTester tester, String part) =>
      tester.widget<Text>(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(part))).data!;

  final locales = {
    const Locale('zh'): (cancel: '取消', delete: '删除', rest: '此操作不可撤销'),
    const Locale('en'): (cancel: 'Cancel', delete: 'Delete', rest: 'This action cannot be undone'),
  };
  final longNames = {
    '2000 个汉字': '订' * 2000,
    '2000 个宽字母': 'W' * 2000,
    '2000 个字、每个字一行': '订\n' * 2000,
    // 一个字由几个码位拼成：从中间截断会留下不成对的码位，文字画不出来
    '很多国旗': 'a${'🇯🇵' * 1000}',
  };

  for (final (textScale, MapEntry(key: locale, value: text)) in [
    for (final scale in [1.3, 2.0])
      for (final entry in locales.entries) (scale, entry),
  ]) {
    for (final MapEntry(key: what, value: name) in longNames.entries) {
      testWidgets('${locale.languageCode}，$textScale 倍字号，订阅名是$what：「取消」「删除」都在屏幕里，后半句还在', (tester) async {
        await openDialog(tester, name, locale, textScale: textScale);

        expect(tester.takeException(), isNull);
        const screen = Rect.fromLTWH(0, 0, 960, 540);
        for (final label in [text.cancel, text.delete]) {
          final button = find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(TvListItem, label));
          final rect = tester.getRect(button);
          expect(screen.contains(rect.topLeft) && rect.bottom <= screen.bottom, isTrue, reason: '「$label」在屏幕外面：$rect');
        }
        expect(find.descendant(of: find.byType(AlertDialog), matching: find.textContaining(text.rest)), findsOneWidget);
        expect(message(tester, '…'), startsWith(locale.languageCode == 'zh' ? '删除「' : 'Delete “'));
      });
    }
  }

  testWidgets('打开时焦点在「取消」上，↓ 一次到「删除」', (tester) async {
    await openDialog(tester, '订' * 2000, const Locale('zh'), textScale: 2);
    bool focused(String label) => Focus.of(
      tester.element(
        find.descendant(of: find.widgetWithText(TvListItem, label), matching: find.byType(TvSurface)).last,
      ),
    ).hasPrimaryFocus;
    expect(focused('取消'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focused('取消'), isFalse);
    final delete = find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(TvListItem, '删除'));
    expect(
      Focus.of(tester.element(find.descendant(of: delete, matching: find.byType(TvSurface)))).hasPrimaryFocus,
      isTrue,
    );
  });

  testWidgets('正常长度的订阅名一字不变', (tester) async {
    const name = '示例订阅 🇯🇵  node-a（每月 500 GB，2 台设备）- example.com';
    await openDialog(tester, name, const Locale('zh'));

    expect(message(tester, 'example.com'), '删除「$name」？');
    expect(message(tester, '不可撤销'), '此操作不可撤销。');
  });
}
