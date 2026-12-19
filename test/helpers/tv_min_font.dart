import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// 图标也是用文字画的（图标字体里的一个字），不算字号。
const _iconFonts = {'CsSymbolsOutline', 'CsSymbolsFilled', 'MaterialIcons'};

/// 现在画着的每一段文字和它的字号（没乘系统字号的倍数）。看不见的字（全透明）不算。
List<(String, double)> drawnFontSizes(WidgetTester tester) {
  final found = <(String, double)>[];
  void visitSpan(InlineSpan span, TextStyle inherited) {
    if (span is! TextSpan) return;
    final style = inherited.merge(span.style);
    final text = span.text ?? '';
    if (text.trim().isNotEmpty && !_iconFonts.contains(style.fontFamily) && style.color?.a != 0) {
      found.add((text, style.fontSize ?? kDefaultFontSize));
    }
    for (final child in span.children ?? const <InlineSpan>[]) {
      visitSpan(child, style);
    }
  }

  void visit(RenderObject object) {
    if (object is RenderParagraph) visitSpan(object.text, const TextStyle());
    object.visitChildren(visit);
  }

  visit(tester.binding.rootElement!.findRenderObject()!);
  return found;
}

/// 电视上的字不小于 [TvStyle.caption]：隔着几米看，再小就看不清。
///
/// 例外只有延迟数字后面的单位「ms」（12）：它跟在 18 的数字后面，看不清也不影响读数。
void expectTvFontSizes(WidgetTester tester) {
  final texts = drawnFontSizes(tester);
  expect(texts, isNotEmpty);
  expect(
    texts.where((t) => t.$2 < TvStyle.caption && !(t.$1 == ' ms' && t.$2 == 12)),
    isEmpty,
    reason: '这些字小于 ${TvStyle.caption}',
  );
}
