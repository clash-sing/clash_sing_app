import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Windows 随包的汉字和微软雅黑都只有常规和粗体两档：写 500 的话汉字落到 400、数字是 500，
/// 同一个名字里数字比汉字粗。没选中的一行在 Windows 上用 400。
void main() {
  for (final compact in [true, false]) {
    testWidgets('没选中的节点名（compact: $compact）：Windows 上用汉字也有的字重', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light, connected: false),
          locale: const Locale('zh'),
          localizationsDelegates: S.localizationsDelegates,
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            body: ProxyTile(name: '香港 01', delay: 80, tested: true, radius: BorderRadius.circular(8), compact: compact, onTap: () {}),
          ),
        ),
      );
      final text = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.textContaining('香港 01', findRichText: true).first, matching: find.byType(RichText), matchRoot: true).first,
      );
      final weights = <FontWeight?>{};
      text.text.visitChildren((span) {
        if (span is TextSpan && (span.text ?? '').contains('香港')) weights.add(span.style?.fontWeight ?? text.text.style?.fontWeight);
        return true;
      });
      expect(weights, {defaultTargetPlatform == TargetPlatform.windows ? FontWeight.w400 : FontWeight.w500});
    }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android}));
  }
}
