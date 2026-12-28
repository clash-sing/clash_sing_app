import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_status.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 侧栏里的出站模式：平板上整行是一种淡色的字；鼠标操作的平台上名称淡、值是正文色。
void main() {
  Future<void> pump(WidgetTester tester, {Locale locale = const Locale('zh'), double width = 400}) => tester.pumpWidget(
    MaterialApp(
      theme: lightTheme,
      locale: locale,
      localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
      supportedLocales: S.supportedLocales,
      home: Scaffold(
        body: Center(
          child: SizedBox(width: width, child: const DesktopStatus(node: 'node-a', mode: 'Rule')),
        ),
      ),
    ),
  );

  RenderParagraph line(WidgetTester tester, String key) => tester.renderObject(find.byKey(ValueKey(key)));

  /// 每一段字和它画出来的样子。
  List<(String, TextStyle)> runs(RenderParagraph p) {
    final out = <(String, TextStyle)>[];
    void walk(InlineSpan span, TextStyle inherited) {
      final style = inherited.merge(span.style);
      if (span is! TextSpan) return;
      if (span.text case final text? when text.isNotEmpty) out.add((text, style));
      for (final child in span.children ?? const <InlineSpan>[]) {
        walk(child, style);
      }
    }

    walk(p.text, const TextStyle());
    return out;
  }

  testWidgets('平板：整行同一个字色、同一个字重，和下面网速那一行一样', (tester) async {
    await pump(tester);
    final speed = runs(line(tester, 'desktop-status-speed')).single.$2;
    final mode = runs(line(tester, 'desktop-status-mode'));
    expect(mode.map((r) => r.$1).join(), '出站模式 Rule');
    expect({for (final (_, s) in mode) s.color}, {speed.color}, reason: '平板上出站模式整行应当是淡色');
    expect({for (final (_, s) in mode) s.fontWeight}, {speed.fontWeight}, reason: '平板上出站模式整行应当一样重');
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('鼠标操作的平台：名称淡、常规字重，值是正文色', (tester) async {
    await pump(tester);
    final tone = AppTone.of(tester.element(find.byType(DesktopStatus)));
    final [(_, name), (value, shown)] = runs(line(tester, 'desktop-status-mode'));
    expect(value, 'Rule');
    expect((name.color, shown.color), (tone.mut, tone.ink));
    expect(name.fontWeight, FontWeight.w400);
  }, variant: TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('英文一行放不下：换到第二行，值不被省略', (tester) async {
    // 测试字体每个字一样宽、比真机宽
    await pump(tester, locale: const Locale('en'), width: 176);
    final mode = line(tester, 'desktop-status-mode');
    expect(mode.text.toPlainText(), 'Outbound mode: Rule');
    expect(mode.didExceedMaxLines, isFalse);
    final lineHeight = mode.getFullHeightForCaret(const TextPosition(offset: 0));
    expect(mode.size.height, greaterThan(lineHeight * 1.5), reason: '应当是两行');
  }, variant: TargetPlatformVariant({TargetPlatform.android, TargetPlatform.windows, TargetPlatform.macOS}));
}
