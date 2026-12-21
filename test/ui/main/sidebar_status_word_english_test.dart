import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/home/mobile/status_word.dart';
import 'package:clash_sing_app/src/ui/main/destop/connect_switch.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面侧栏底部的状态词，英文。测试环境默认的字体每个字母都是方块，量不出真实宽度：
/// 这个文件装上真实的 Roboto Flex 再量（单独一个文件，不影响别的测试）。
void main() {
  setUpAll(() async {
    final loader = FontLoader('RobotoFlex');
    for (final weight in [400, 500, 600, 700, 800]) {
      final bytes = File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  });

  Future<void> pump(
    WidgetTester tester,
    ConnectionPhase phase,
    double scale, {
    Locale locale = const Locale('en'),
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(900, 700);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: locale,
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Row(
            children: [
              DesktopSidebar(
                index: 0,
                onDestination: (_) {},
                phase: phase,
                hasSubscription: true,
                onPower: () {},
                dense: true,
                titleBarInset: false,
              ),
              const Expanded(child: SizedBox()),
            ],
          ),
        ),
      ),
    );
    // 连接中有一个不停转的进度指示，不能用 pumpAndSettle
    await tester.pump(const Duration(seconds: 1));
  }

  const words = {
    ConnectionPhase.idle: 'Not connected',
    ConnectionPhase.connecting: 'Connecting',
    ConnectionPhase.connected: 'Connected',
    ConnectionPhase.disconnecting: 'Disconnecting',
    ConnectionPhase.failed: 'Connection failed',
  };

  for (final scale in [1.0, 1.5]) {
    testWidgets('英文 $scale 倍字号：侧栏的五种状态词都写得全，不缩小；换状态时开关不挪地方', (tester) async {
      Offset? switchAt;
      for (final MapEntry(key: phase, value: word) in words.entries) {
        await pump(tester, phase, scale);
        final at = tester.getCenter(find.byType(ConnectSwitch));
        switchAt ??= at;
        expect(at, switchAt, reason: '$word 时开关挪了地方');
        final text = find.descendant(of: find.byType(StatusWord), matching: find.text(word));
        expect(text, findsOneWidget, reason: word);
        final paragraph = tester.renderObject<RenderParagraph>(text);
        expect(paragraph.didExceedMaxLines, isFalse, reason: '$word 在 $scale 倍字号下被截断');
        // 按词折行，不把一个词从中间拆开
        for (final part in word.split(' ')) {
          final start = word.indexOf(part);
          final boxes = paragraph.getBoxesForSelection(
            TextSelection(baseOffset: start, extentOffset: start + part.length),
          );
          expect({for (final b in boxes) b.top}, hasLength(1), reason: '$word 的「$part」被拆到两行');
        }
        final box = tester.renderObject<RenderBox>(text);
        final painted = MatrixUtils.transformRect(box.getTransformTo(null), Offset.zero & box.size);
        expect(painted.height / box.size.height, closeTo(1, 0.001), reason: '$word 不应被缩小');
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('中文：状态词放得下，和开关在同一行', (tester) async {
    for (final phase in ConnectionPhase.values) {
      await pump(tester, phase, 1, locale: const Locale('zh'));
      expect(
        tester.getCenter(find.byType(StatusWord)).dy,
        closeTo(tester.getCenter(find.byType(ConnectSwitch)).dy, 0.5),
        reason: '$phase',
      );
    }
  });
}
