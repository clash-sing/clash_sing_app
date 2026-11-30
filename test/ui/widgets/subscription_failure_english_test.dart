import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  });

  test('「Certificate settings」的胶囊加上原因那一句，在 340 宽的屏上放得下（原因最多两行）', () {
    final en = lookupS(const Locale('en'));
    expect(en.syncActionCertificate, 'Certificate settings');
    TextPainter paint(String text, double size, {double maxWidth = double.infinity, int? maxLines}) => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontFamily: 'RobotoFlex', fontSize: size, fontWeight: FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
    )..layout(maxWidth: maxWidth);

    // 胶囊：字 13 号，左右各 14
    final capsule = paint(en.syncActionCertificate, 13).width + 28;
    // 这一行的宽：屏宽 340，页面左右各 14，条目内边距左右共 26（订阅条目测试里量到的）
    const row = 340.0 - 28 - 26;
    // 失败标志 14 + 4，原因和胶囊之间 8
    final room = row - 14 - 4 - 8 - capsule;
    expect(room, greaterThan(80), reason: '胶囊宽 $capsule，原因只剩 $room');
    final reason = paint(syncFailedText(en, SyncFailure.certificate), 12, maxWidth: room, maxLines: 2);
    expect(reason.didExceedMaxLines, isFalse, reason: '原因在 $room 宽里要超过两行');
  });
}
