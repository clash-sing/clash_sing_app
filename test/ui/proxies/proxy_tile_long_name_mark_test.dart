import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台的节点行：名字放不下时先截断名字，「连接后使用」「正在使用」标记留着，
/// 鼠标停着时的全文提示里也带上标记。名字放得下时标记紧跟在名字后面，样式不变。
void main() {
  const longName = 'node-a 示例订阅 很长很长很长很长很长很长很长很长的节点名';

  Future<void> pump(WidgetTester tester, Widget tile, {double width = 260}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Column(children: [SizedBox(width: width, child: tile)]),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  ProxyTile tile(String name, {bool willUse = false, bool inUse = false, bool compact = false}) => ProxyTile(
    name: name,
    delay: 120,
    tested: true,
    radius: const BorderRadius.all(Radius.circular(8)),
    dense: true,
    compact: compact,
    willUse: willUse,
    inUse: inUse,
    type: 'Shadowsocks',
    onTap: () {},
  );

  /// 节点行里含 [text] 的那一段文字。
  RenderParagraph paragraphWith(WidgetTester tester, String text) {
    final found = tester
        .renderObjectList<RenderParagraph>(
          find.descendant(of: find.byType(ProxyTile), matching: find.byType(RichText)),
        )
        .where((p) => p.text.toPlainText().contains(text))
        .toList();
    expect(found, hasLength(1), reason: '节点行里应当恰好有一段文字含「$text」');
    return found.single;
  }

  /// [text] 在屏幕上画出来的范围（全局坐标）。
  Rect rectOf(WidgetTester tester, String text) {
    final p = paragraphWith(tester, text);
    final start = p.text.toPlainText().indexOf(text);
    final boxes = p.getBoxesForSelection(TextSelection(baseOffset: start, extentOffset: start + text.length));
    final local = boxes.map((b) => b.toRect()).reduce((a, b) => a.expandToInclude(b));
    return local.shift(p.localToGlobal(Offset.zero));
  }

  Future<void> hoverOn(WidgetTester tester, Offset at) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(at);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  }

  for (final (label, mark, willUse, inUse) in [
    ('连接后使用', '连接后使用', true, false),
    ('正在使用', '正在使用', false, true),
  ]) {
    testWidgets('名字很长：「$label」完整画出，被截断的是名字，全文提示带上它', (tester) async {
      await pump(tester, tile(longName, willUse: willUse, inUse: inUse));
      final name = paragraphWith(tester, 'node-a');
      expect(name.didExceedMaxLines, isTrue, reason: '这一行的名字应当放不下（测试的前提）');
      final markText = paragraphWith(tester, mark);
      expect(markText.didExceedMaxLines, isFalse, reason: '「$mark」不应当被省略号截掉');
      // 标记整段落在这一行里面
      final row = tester.getRect(find.byType(ProxyTile));
      final r = rectOf(tester, mark);
      expect(r.right, lessThanOrEqualTo(row.right));
      expect(r.width, greaterThan(0));

      await hoverOn(tester, tester.getCenter(find.byType(RichText).first));
      final tips = tester.widgetList<Tooltip>(find.byType(Tooltip)).map((t) => t.message ?? '').where((m) => m.isNotEmpty);
      expect(tips, isNotEmpty, reason: '名字截断时鼠标停着应当有全文提示');
      expect(tips.any((m) => m.contains(longName) && m.contains(mark)), isTrue, reason: '全文提示应当含名字和「$mark」');
    }, variant: TargetPlatformVariant.desktop());
  }

  testWidgets('多列的小格：名字很长时「正在使用」同样留着', (tester) async {
    await pump(tester, tile(longName, inUse: true, compact: true), width: 200);
    expect(paragraphWith(tester, 'node-a').didExceedMaxLines, isTrue, reason: '这一格的名字应当放不下（测试的前提）');
    expect(paragraphWith(tester, '正在使用').didExceedMaxLines, isFalse, reason: '「正在使用」不应当被省略号截掉');
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('名字放得下：标记紧跟在名字后面，11 号、w600、浅色；这一行仍高 36', (tester) async {
    await pump(tester, tile('node-a', willUse: true), width: 600);
    final name = rectOf(tester, 'node-a');
    final mark = rectOf(tester, '连接后使用');
    // 中间只隔着两个 11 号的空格
    expect(mark.left - name.right, inInclusiveRange(0, 2 * 11 + 1));
    expect(mark.bottom, closeTo(name.bottom, 3));
    expect(tester.getSize(find.byType(ProxyTile)).height, 36);
    final p = paragraphWith(tester, '连接后使用');
    TextStyle? styleOf(InlineSpan span) {
      TextStyle? found;
      span.visitChildren((s) {
        if (s is TextSpan && (s.text ?? '').contains('连接后使用')) {
          found = s.style;
          return false;
        }
        return true;
      });
      return found;
    }

    final style = styleOf(p.text);
    final tone = AppTone.of(tester.element(find.byType(ProxyTile)));
    expect(style?.fontSize, 11);
    expect(style?.fontWeight, FontWeight.w600);
    expect(style?.color, tone.mut);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets('名字放得下：鼠标停着不出提示', (tester) async {
    await pump(tester, tile('node-a', willUse: true), width: 600);
    await hoverOn(tester, tester.getCenter(find.byType(RichText).first));
    final tips = tester.widgetList<Tooltip>(find.byType(Tooltip)).map((t) => t.message ?? '').where((m) => m.isNotEmpty);
    expect(tips, isEmpty);
  }, variant: TargetPlatformVariant.desktop());

  // 系统字号放大、列表又窄时，标记本身也放不下：先截名字，再截标记，不溢出
  testWidgets('字号 2 倍、列表很窄：标记也放不下时不溢出', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(2)),
          child: Scaffold(
            body: Column(children: [SizedBox(width: 460, child: tile('🇯🇵 node-a', willUse: true))]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final mark = tester.renderObject<RenderParagraph>(find.textContaining('连接后使用'));
    expect(mark.didExceedMaxLines, isTrue, reason: '标记放不下：截断，不是画到格子外面');
  }, variant: TargetPlatformVariant.desktop());
}
