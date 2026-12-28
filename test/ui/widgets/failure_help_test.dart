import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/failure_help.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _fill = Color(0xFFDDEEFF);
const _noteHeight = 20.0;
const _link = ValueKey('link');
const _copy = ValueKey('copy');

/// 失败说明下面两颗胶囊的排法，英文界面。测试环境默认的字体每个字母都是方块，比真实字体
/// 宽一倍，折不折行量不准：这个文件装上真实的 Roboto Flex 再量。
void main() {
  setUpAll(() async {
    for (final family in ['RobotoFlex', 'Roboto']) {
      final loader = FontLoader(family);
      for (final weight in [400, 500, 600, 700, 800]) {
        final bytes = File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
    }
  });

  /// 在 [width] 宽的地方画一处失败说明，系统字号 [scale] 倍。
  Future<void> pump(
    WidgetTester tester, {
    required double width,
    double scale = 1,
    Widget? trailing,
    double trailingWidth = 0,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: width,
              child: FailureHelp(
                note: const SizedBox(height: _noteHeight),
                url: 'https://example.com/help',
                problem: 'example',
                color: const Color(0xFF112233),
                fill: _fill,
                linkKey: _link,
                copyKey: _copy,
                trailing: trailing,
                trailingWidth: trailingWidth,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// 胶囊看得见的那一块底色。
  Rect plate(WidgetTester tester, Key key) => tester.getRect(
    find.descendant(
      of: find.byKey(key),
      matching: find.byWidgetPredicate(
        (widget) => widget is DecoratedBox && widget.decoration is ShapeDecoration && (widget.decoration as ShapeDecoration).color == _fill,
      ),
    ),
  );

  testWidgets('字号 2 倍、折成两行时，两颗胶囊的底色之间隔 8', (tester) async {
    // 保存页在 360、390 宽的屏上，留给这一处的宽度（页面左右各 14，说明左 22 右 14）
    for (final width in [360.0 - 64, 390.0 - 64]) {
      await pump(tester, width: width, scale: 2);
      final link = plate(tester, _link);
      final copy = plate(tester, _copy);
      expect(copy.left, link.left, reason: '$width 宽应当折成两行');
      expect(find.byIcon(CsIcons.openInNew), findsNothing, reason: '折行之前先去掉图标');
      expect(copy.top - link.bottom, closeTo(8, 0.01), reason: '$width 宽：折行后两颗胶囊的底色之间隔 8');
    }
  });

  testWidgets('字号 1、1.1、1.3、2 倍：胶囊的底色和上面的说明、下面的边之间都隔 8', (tester) async {
    for (final scale in [1.0, 1.1, 1.3, 2.0]) {
      await pump(tester, width: 390 - 64, scale: scale);
      expect(plate(tester, _link).top - (8 + _noteHeight), closeTo(8, 0.01), reason: '$scale 倍：离说明');
      expect(tester.getRect(find.byType(FailureHelp)).bottom - plate(tester, _copy).bottom, closeTo(8, 0.01), reason: '$scale 倍：离下面');
    }
  });

  testWidgets('鼠标操作的平台上可点的高度是 36，不是 48：胶囊的底色和上面的说明、下面的边之间仍隔 8', (tester) async {
    for (final scale in [1.0, 1.1, 1.3]) {
      await pump(tester, width: 600, scale: scale);
      final box = tester.getRect(find.byType(FailureHelp));
      expect(plate(tester, _link).top - (box.top + 8 + _noteHeight), moreOrLessEquals(8, epsilon: 0.01), reason: '$scale');
      expect(box.bottom - plate(tester, _link).bottom, moreOrLessEquals(8, epsilon: 0.01), reason: '$scale');
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('鼠标操作的平台、右边有键：两颗胶囊和那颗键在同一行，离上面的说明同样隔 8', (tester) async {
    const retry = ValueKey('retry');
    await pump(tester, width: 600, trailing: const SizedBox(key: retry, width: 80, height: 36));
    final note = tester.getRect(find.byType(FailureHelp)).top + 8 + _noteHeight;
    expect(plate(tester, _link).top - note, moreOrLessEquals(8, epsilon: 0.01));
    expect(tester.getRect(find.byKey(retry)).center.dy, moreOrLessEquals(plate(tester, _link).center.dy, epsilon: 0.01));
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('一行放得下时，两颗胶囊在同一行，高度只有一行', (tester) async {
    await pump(tester, width: 390 - 64);
    expect(plate(tester, _copy).top, plate(tester, _link).top);
    expect(tester.getRect(find.byKey(_link)).top, 8 + _noteHeight);
    expect(tester.getSize(find.byType(FailureHelp)).height, 8 + _noteHeight + 48);
  });

  testWidgets('右边有键、三颗放不进一行：两颗胶囊在一行，那颗键另起一行，都靠左；两块底色之间隔 16', (tester) async {
    const retry = ValueKey('retry');
    const key = SizedBox(key: retry, width: 80, height: 48);
    // 两颗放得下、三颗放不下的宽度
    await pump(tester, width: 256, trailing: key, trailingWidth: 80);
    final link = plate(tester, _link), copy = plate(tester, _copy), action = tester.getRect(find.byKey(retry));
    expect(copy.top, link.top, reason: '两个帮助按钮不拆开');
    expect(action.left, link.left);
    expect(action.top + 8 - link.bottom, closeTo(16, 0.01));
    expect(tester.getSize(find.byType(FailureHelp)).height, 8 + _noteHeight + 48 * 2);

    // 宽一点，三颗在同一行：那颗键靠右
    await pump(tester, width: 390, trailing: key, trailingWidth: 80);
    expect(tester.getRect(find.byKey(retry)).right, 390);
    expect(tester.getSize(find.byType(FailureHelp)).height, 8 + _noteHeight + 48);
  });

  testWidgets('手机上两颗胶囊的字和「重试」一样大', (tester) async {
    await pump(tester, width: 340);
    for (final word in ['How to fix this', 'Copy for AI']) {
      final text = find.text(word);
      expect(tester.widget<Text>(text).style!.fontSize, CapsuleSize.action.fontSize, reason: word);
    }
  });
}
