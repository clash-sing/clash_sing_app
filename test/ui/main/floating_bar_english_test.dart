import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/floating_bar.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 英文的导航名字比中文长。测试环境默认的字体每个字母都是方块，比真实字体宽一倍，
/// 量不出真实情况：这个文件装上真实的 Roboto Flex 再量（单独一个文件，不影响别的测试）。
void main() {
  setUpAll(() async {
    final loader = FontLoader('RobotoFlex');
    for (final weight in [400, 500, 600, 700, 800]) {
      final bytes = File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  });

  testWidgets('英文界面：选中项的名字在设计宽度下完整（给它留的宽度按实际文字算）', (tester) async {
    double natural(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: lightTheme.textTheme.labelLarge),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    for (final (branch, text) in [(0, 'Home'), (1, 'Proxies'), (2, 'Profiles'), (4, 'Settings')]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          locale: const Locale('en'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            body: Center(
              // 340 宽的页面里，底部栏左右各留 12
              child: SizedBox(
                width: 316,
                child: FloatingBar(
                  index: branch,
                  onDestination: (_) {},
                  phase: ConnectionPhase.idle,
                  onPower: () {},
                  hasSubscription: true,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      // 真实字体下不是方块字：名字应该比 14 号方块字窄得多
      expect(natural(text), lessThan(text.length * 10), reason: '$text 没有用上真实字体');
      // 栏里的文字还带一点字距，会比这里量的略宽；只要不比本来的宽度窄，就是没被截
      expect(tester.getSize(find.text(text)).width, greaterThanOrEqualTo(natural(text) - 0.5), reason: text);
    }
  });

  testWidgets('英文加大字号：选中项的名字要么完整（可以缩小一点），要么不写只留图标，不出现截了一半淡出的字', (tester) async {
    for (final scale in [1.3, 1.6, 2.0]) {
      for (final width in [316.0, 384.0]) {
        for (final (branch, text) in [(0, 'Home'), (1, 'Proxies'), (2, 'Profiles'), (4, 'Settings')]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: lightTheme,
              locale: const Locale('en'),
              localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
              supportedLocales: S.supportedLocales,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: width,
                    child: FloatingBar(
                      index: branch,
                      onDestination: (_) {},
                      phase: ConnectionPhase.idle,
                      onPower: () {},
                      hasSubscription: true,
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
          final label = find.text(text);
          if (label.evaluate().isEmpty) continue; // 只留图标
          final paragraph = tester.renderObject<RenderParagraph>(label);
          final needed = paragraph.getMaxIntrinsicWidth(double.infinity);
          expect(paragraph.size.width, greaterThanOrEqualTo(needed - 0.5), reason: '$text 在 $width 宽、$scale 倍下被截了');
        }
      }
    }
  });

  testWidgets('中文默认字号：选中项的名字照常写着，字号不变', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 316,
              child: FloatingBar(index: 1, onDestination: (_) {}, phase: ConnectionPhase.idle, onPower: () {}, hasSubscription: true),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    final paragraph = tester.renderObject<RenderParagraph>(find.text('节点'));
    expect(paragraph.text.style!.fontSize, 14);
  });
}
