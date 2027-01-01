import 'dart:io';

import 'package:clash_sing_app/src/ui/widgets/flag_badge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 单独画的一面国旗：Windows 上画随包的图（emoji 字体的位图在 Windows 上按最近邻缩放，有锯齿），
/// macOS 上也是（系统字体的旗同样字号下只有这份的四分之三大），别的平台、没有图的旗照旧画字。占位和原来那段字一样（macOS 上按图的大小），读屏读的都是那段字。
void main() {
  final windows = TargetPlatformVariant.only(TargetPlatform.windows);
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);
  final others = TargetPlatformVariant({
    TargetPlatform.android,
    TargetPlatform.iOS,
    TargetPlatform.linux,
    TargetPlatform.fuchsia,
  });

  // 随包 emoji 字体的度量，直接从字体文件里读：图要画在这份字体的旗原来的位置上
  late double ascender, descender, ppem, bitmapAboveBaseline, bitmapWidth, bitmapHeight;
  setUpAll(() {
    final font = ByteData.sublistView(File('assets/fonts/NotoColorEmoji.ttf').readAsBytesSync());
    int table(String tag) {
      for (var i = 0; i < font.getUint16(4); i++) {
        final at = 12 + 16 * i;
        if (String.fromCharCodes(font.buffer.asUint8List(font.offsetInBytes + at, 4)) == tag) {
          return font.getUint32(at + 8);
        }
      }
      throw StateError(tag);
    }

    final hhea = table('hhea');
    ascender = font.getInt16(hhea + 4).toDouble();
    descender = -font.getInt16(hhea + 6).toDouble();
    // 第一档位图（唯一一档）：一个 em 多少像素、这一档的 ascender（每面旗的位图都顶到这里）
    final strike = table('CBLC') + 8;
    bitmapAboveBaseline = font.getInt8(strike + 16).toDouble();
    ppem = font.getUint8(strike + 44).toDouble();
    // 图本身的像素大小：PNG 的 IHDR
    final png = ByteData.sublistView(File('assets/flags/jp.png').readAsBytesSync());
    bitmapWidth = png.getUint32(16).toDouble();
    bitmapHeight = png.getUint32(20).toDouble();
  });

  const reference = ValueKey('reference');

  Future<void> pump(WidgetTester tester, List<Widget> children, {double textScale = 1}) async {
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: DefaultTextStyle(
            style: const TextStyle(color: Color(0xFF000000)),
            child: Align(
              alignment: Alignment.topLeft,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
            ),
          ),
        ),
      ),
    );
  }

  /// 这段字画出来了没有（藏起来只占位的不算）。
  bool painted(WidgetTester tester, String text) {
    final element = tester.element(find.text(text));
    var hidden = false;
    element.visitAncestorElements((a) {
      final w = a.widget;
      if (w is Visibility && !w.visible) hidden = true;
      if (w is Opacity && w.opacity == 0) hidden = true;
      return !hidden;
    });
    return !hidden;
  }

  testWidgets('Windows：有图的国旗画成随包的图，按 medium 取样，字不画出来', (tester) async {
    await pump(tester, [const FlagBadge('🇯🇵', fontSize: 17)]);
    final image = tester.widget<Image>(find.descendant(of: find.byType(FlagBadge), matching: find.byType(Image)));
    expect((image.image as AssetImage).assetName, 'assets/flags/jp.png');
    expect(image.filterQuality, FilterQuality.medium);
    expect(painted(tester, '🇯🇵'), isFalse);
  }, variant: windows);

  testWidgets('不是 Windows、macOS：照旧画字', (tester) async {
    await pump(tester, [const FlagBadge('🇯🇵', fontSize: 17)]);
    expect(find.byType(Image), findsNothing);
    expect(painted(tester, '🇯🇵'), isTrue);
  }, variant: others);

  testWidgets('Windows：没有图的旗、不是一面旗的字照旧画字', (tester) async {
    for (final text in ['🇹🇼', '🇿🇿', '🇯', 'JP']) {
      await pump(tester, [FlagBadge(text, fontSize: 17)]);
      expect(find.byType(Image), findsNothing, reason: text);
      expect(painted(tester, text), isTrue, reason: text);
    }
  }, variant: windows);

  for (final (fontSize, height, scaler, textScale) in [
    (17.0, 1.0, null, 1.0),
    (44.0, 1.0, null, 1.0),
    (17.0, 1.0, null, 1.5),
    (44.0, 1.1, TextScaler.noScaling, 1.5),
  ]) {
    final desc = '字号 $fontSize、行高 $height、系统文字 $textScale 倍${scaler == null ? '' : '（不跟着放大）'}';

    testWidgets('Windows：换成图以后这一格和原来的字一样宽、一样高（$desc）', (tester) async {
      await pump(tester, textScale: textScale, [
        Text('🇯🇵', key: reference, textScaler: scaler, style: TextStyle(fontSize: fontSize, height: height)),
        FlagBadge('🇯🇵', fontSize: fontSize, height: height, textScaler: scaler),
      ]);
      expect(find.descendant(of: find.byType(FlagBadge), matching: find.byType(Image)), findsOneWidget);
      expect(tester.getSize(find.byType(FlagBadge)), tester.getSize(find.byKey(reference)));
    }, variant: windows);

    testWidgets('Windows：图画在字体位图原来的位置上，大小也一样（$desc）', (tester) async {
      await pump(tester, textScale: textScale, [
        Text('🇯🇵', key: reference, textScaler: scaler, style: TextStyle(fontSize: fontSize, height: height)),
        FlagBadge('🇯🇵', fontSize: fontSize, height: height, textScaler: scaler),
      ]);
      final s = (scaler ?? TextScaler.linear(textScale)).scale(fontSize);
      // 原来那段字的行框高 s × 行高，基线在行框里 ascender / (ascender + descender) 的位置
      final baseline = s * height * ascender / (ascender + descender);
      final cell = tester.getRect(find.byType(FlagBadge));
      final image = tester.getRect(find.descendant(of: find.byType(FlagBadge), matching: find.byType(RawImage)));
      expect(image.left, moreOrLessEquals(cell.left, epsilon: 0.01));
      expect(image.width, moreOrLessEquals(s * bitmapWidth / ppem, epsilon: 0.01));
      expect(image.height, moreOrLessEquals(s * bitmapHeight / ppem, epsilon: 0.01));
      expect(image.top, moreOrLessEquals(cell.top + baseline - s * bitmapAboveBaseline / ppem, epsilon: 0.01));
    }, variant: windows);
  }

  testWidgets('读屏：Windows 上画成图的这一格和原来的字读法一样（读这段字本身，不当成图片）', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [const FlagBadge('🇯🇵', fontSize: 17)]);
    expect(find.byType(Image), findsOneWidget);
    final node = tester.getSemantics(find.bySemanticsLabel('🇯🇵'));
    expect(node, isSemantics(label: '🇯🇵', textDirection: TextDirection.ltr, isImage: false));
    final data = node.getSemanticsData();

    // 原来的画法：一段字
    await pump(tester, [const Text('🇯🇵', style: TextStyle(fontSize: 17, height: 1))]);
    final original = tester.getSemantics(find.bySemanticsLabel('🇯🇵')).getSemanticsData();
    expect(data.label, original.label);
    expect(data.textDirection, original.textDirection);
    expect(data.flagsCollection, original.flagsCollection);
    semantics.dispose();
  }, variant: windows);

  group('macOS：和 Windows 画得一样大、在一样的位置', () {
    for (final (fontSize, height, scaler, textScale) in [(17.0, 1.0, null, 1.5), (44.0, 1.1, TextScaler.noScaling, 1.5)]) {
      testWidgets('字号 $fontSize、行高 $height${scaler == null ? '' : '（不跟着放大）'}', (tester) async {
        await pump(tester, textScale: textScale, [
          FlagBadge('🇯🇵', fontSize: fontSize, height: height, textScaler: scaler),
        ]);
        final s = (scaler ?? TextScaler.linear(textScale)).scale(fontSize);
        // 这一格按图的大小占，不按系统字体里旗的宽度（那个窄一截，图会伸出去压到后面的名字）
        final cell = tester.getRect(find.byType(FlagBadge));
        expect(cell.width, moreOrLessEquals(s * bitmapWidth / ppem, epsilon: 0.01));
        expect(cell.height, moreOrLessEquals(s * height, epsilon: 0.01));
        final image = tester.getRect(find.descendant(of: find.byType(FlagBadge), matching: find.byType(RawImage)));
        final baseline = s * height * ascender / (ascender + descender);
        expect(image.left, moreOrLessEquals(cell.left, epsilon: 0.01));
        expect(image.width, moreOrLessEquals(s * bitmapWidth / ppem, epsilon: 0.01));
        expect(image.top, moreOrLessEquals(cell.top + baseline - s * bitmapAboveBaseline / ppem, epsilon: 0.01));
        expect(painted(tester, '🇯🇵'), isFalse);
      }, variant: macOS);
    }

    testWidgets('读屏读的还是这段字；没有图的旗照旧画字', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, [const FlagBadge('🇯🇵', fontSize: 17)]);
      expect(find.byType(Image), findsOneWidget);
      expect(tester.getSemantics(find.bySemanticsLabel('🇯🇵')), isSemantics(label: '🇯🇵', isImage: false));
      semantics.dispose();
      await pump(tester, [const FlagBadge('🇿🇿', fontSize: 17)]);
      expect(find.byType(Image), findsNothing);
      expect(painted(tester, '🇿🇿'), isTrue);
    }, variant: macOS);
  });
}
