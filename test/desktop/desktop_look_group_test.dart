import 'dart:ui' show Brightness;

import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter_test/flutter_test.dart';

/// 设置页一组的卡片：和内容面分得开，又不压过卡片里的输入框。
void main() {
  for (final brightness in Brightness.values) {
    for (final connected in [false, true]) {
      test('$brightness，${connected ? '已连接' : '未连接'}：卡片的明暗在内容面和输入框之间，三样都分得开', () {
        final tone = AppTone.resolve(brightness, connected: connected, desktop: true);
        final sheet = DesktopLook.sheet(tone, brightness).computeLuminance();
        final card = DesktopLook.group(tone).computeLuminance();
        final field = DesktopLook.fill(tone).computeLuminance();
        // 对比度：克制（不到 1.12），但看得出（至少 1.02）
        double ratio(double a, double b) => (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
        expect(ratio(sheet, card), inInclusiveRange(1.02, 1.12), reason: '内容面和卡片');
        expect(ratio(card, field), greaterThanOrEqualTo(1.02), reason: '卡片和输入框');
        if (brightness == Brightness.light) {
          expect(sheet > card && card > field, isTrue);
        } else {
          expect(sheet < card && card < field, isTrue);
        }
      });
    }
  }
}
