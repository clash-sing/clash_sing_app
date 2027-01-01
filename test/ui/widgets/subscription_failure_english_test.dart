import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'subscription_row_harness.dart';

/// 订阅条目的失败行，英文、340 宽的屏。测试环境默认的字体每个字母都是方块，比真实字体
/// 宽一倍，量不出真实情况：这个文件装上真实的 Roboto Flex 再量（和
/// `floating_bar_english_test.dart` 同一种做法）。
void main() {
  setUpAll(() async {
    final loader = FontLoader('RobotoFlex');
    for (final weight in [400, 500, 600, 700, 800]) {
      final bytes = File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
    // 条目测试里的 MaterialApp 不带主题，默认字体族是 Roboto：装上同一套 Roboto Flex 的文件，
    // 条目里的字也按真实字体排
    final roboto = FontLoader('Roboto');
    for (final weight in [400, 500, 600, 700, 800]) {
      final bytes = File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync();
      roboto.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await roboto.load();
  });

  for (final (screen, scale) in [(340.0, 1.0), (320.0, 1.3)]) {
  test('证书问题的胶囊加上原因那一句，在 $screen 宽、字号 $scale 倍的屏上放得下（原因最多三行）', () {
    final en = lookupS(const Locale('en'));
    expect(en.syncActionCertificateShort, 'Certificate');
    TextPainter paint(String text, double size, {double maxWidth = double.infinity, int? maxLines}) => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: 'RobotoFlex', fontSize: size * scale, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
    )..layout(maxWidth: maxWidth);

    // 胶囊：字 13 号，左右各 14
    final capsule = paint(en.syncActionCertificateShort, 13).width + 28;
    // 这一行的宽：屏宽，页面左右各 14，条目内边距左右共 26（订阅条目测试里量到的），失败行右边留 10
    final row = screen - 28 - 26 - 10;
    // 失败标志 14 + 4，原因和胶囊之间 8
    final room = row - 14 - 4 - 8 - capsule;
    expect(room, greaterThan(80), reason: '胶囊宽 $capsule，原因只剩 $room');
    final reason = paint(syncFailedText(en, SyncFailure.certificate), 12, maxWidth: room, maxLines: 3);
    expect(reason.didExceedMaxLines, isFalse, reason: '原因在 $room 宽里要超过三行');
  });
  }

  testWidgets('节点不能用的失败行：节点名长时原因也不被截掉；别的类别仍最多三行', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(340, 700);
    addTearDown(tester.view.reset);
    final en = lookupS(const Locale('en'));
    const longA = 'node-a-with-a-rather-long-suffix-for-layout';
    const longB = 'node-b-with-a-rather-long-suffix-for-layout';
    String rejected(List<String> names) =>
        'Invalid nodes cannot be skipped: route.final references node: x '
        '(skipped: ${names.map((name) => '$name (vless): invalid uuid').join('; ')})';
    late Object error;
    final (:cubit, :id) = await pumpSubscriptionRow(
      tester,
      locale: const Locale('en'),
      fetcher: (profile) async => throw error,
    );

    // 认不出名字 / 一个 / 两个 / 多于两个
    for (final names in [
      <String>[],
      [longA],
      [longA, longB],
      [longA, longB, 'node-c'],
    ]) {
      error = names.isEmpty
          ? Exception('Invalid nodes cannot be skipped: route.final references node: x')
          : Exception(rejected(names));
      await tester.runAsync(() => cubit.sync(id, toast: false));
      await tester.pumpAndSettle();
      final text = syncFailedText(en, SyncFailure.nodesRejected, nodes: names);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: find.byKey(const ValueKey('subscription_failure')), matching: find.text(text)),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: '「$text」被截掉了');
      // 红字不是链接的样子，说明又占好几行：只有下面一行的两处动作可点
      final help = find.byKey(const ValueKey('subscription_failure_help'));
      final words = tester.getRect(find.descendant(of: help, matching: find.text(en.viewHelp)));
      expect(tester.getRect(find.text(text)).bottom, lessThanOrEqualTo(words.top - 4), reason: text);
      expect(tester.getSize(help).height, greaterThanOrEqualTo(48));
      // 说明用满这一行的宽度，不给下面那颗键让位置
      final box = tester.renderObject<RenderBox>(find.text(text));
      final line = tester.getRect(find.byKey(const ValueKey('subscription_failure')));
      expect(box.constraints.maxWidth, closeTo(line.width - 18, 1), reason: text);
      // 右边那颗键和这一行对齐，不悬在说明和它中间
      final action = find.byKey(const ValueKey('subscription_failure_capsule'));
      final link = find.descendant(of: help, matching: find.text(en.viewHelp));
      expect(tester.getCenter(action).dy, closeTo(tester.getCenter(link).dy, 1), reason: text);
      // 340 宽的英文界面，两个动作仍在同一行，不和右边的键重叠
      final copy = tester.getRect(find.byKey(const ValueKey('subscription_failure_copy')));
      expect(copy.center.dy, closeTo(tester.getCenter(help).dy, 0.5), reason: text);
      expect(copy.right, lessThanOrEqualTo(tester.getRect(action).left), reason: text);
      // 说明有几行时，失败标志在第一行旁边，不在正中间
      final icon = find.descendant(of: find.byKey(const ValueKey('subscription_failure')), matching: find.byIcon(CsIcons.syncProblem));
      expect(tester.getRect(icon).center.dy - tester.getRect(find.text(text)).top, lessThan(12), reason: text);
    }

    // 证书问题：仍最多三行，放不下时加省略号
    error = DioException(type: DioExceptionType.badCertificate, requestOptions: RequestOptions());
    await tester.runAsync(() => cubit.sync(id, toast: false));
    await tester.pumpAndSettle();
    final certificate = tester.widget<Text>(find.text(syncFailedText(en, SyncFailure.certificate)));
    expect(certificate.maxLines, 3);
    expect(certificate.overflow, TextOverflow.ellipsis);
    // 屏幕窄，键上写短的；读屏念完整的
    final action = find.byKey(const ValueKey('subscription_failure_action'));
    expect(find.descendant(of: action, matching: find.text('Certificate')), findsOneWidget);
    expect(tester.getSemantics(action).label, 'Certificate settings, $kRowName');
  });
}
