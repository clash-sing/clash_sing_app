import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// WCAG 2 的对比度。
double contrast(Color a, Color b) {
  double lum(Color c) {
    double f(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
  }

  final la = lum(a), lb = lum(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  test('没有订阅时的电源键（整键变淡）：圆环对底部栏不低于 3:1', () {
    for (final b in [Brightness.light, Brightness.dark]) {
      final t = AppTone.resolve(b, connected: false);
      final ring = Color.alphaBlend(t.powerRing.withValues(alpha: PowerButton.disabledOpacity), t.bar);
      expect(contrast(ring, t.bar), greaterThanOrEqualTo(3.0), reason: '$b');
    }
  });

  final tones = {
    '浅色未连接': AppTone.resolve(Brightness.light, connected: false),
    '浅色已连接': AppTone.resolve(Brightness.light, connected: true),
    '深色未连接': AppTone.resolve(Brightness.dark, connected: false),
    '深色已连接': AppTone.resolve(Brightness.dark, connected: true),
    '浅色已连接（桌面）': AppTone.resolve(Brightness.light, connected: true, desktop: true),
    '深色已连接（桌面）': AppTone.resolve(Brightness.dark, connected: true, desktop: true),
  };

  group('弹层（底部面板、更新弹窗）', () {
    for (final connected in [false, true]) {
      test('深色${connected ? '已连接' : '未连接'}：和压暗的页面分得开，里面的拼块比它亮一档，字不低于 4.5:1', () {
        final t = AppTone.resolve(Brightness.dark, connected: connected), sheet = t.sheet(Brightness.dark);
        expect(sheet.page, t.bar);
        for (final under in [t.page, t.card]) {
          expect(contrast(sheet.page, Color.alphaBlend(t.scrim, under)), greaterThanOrEqualTo(1.3), reason: '$under');
        }
        expect(contrast(sheet.card, sheet.page), greaterThanOrEqualTo(1.14));
        expect(sheet.card.computeLuminance(), greaterThan(sheet.page.computeLuminance()));
        for (final surface in [sheet.page, sheet.card]) {
          for (final text in [sheet.ink, sheet.mut, sheet.bad, sheet.sel]) {
            expect(contrast(text, surface), greaterThanOrEqualTo(4.5), reason: '$text / $surface');
          }
        }
        expect(contrast(sheet.page, sheet.bad), greaterThanOrEqualTo(4.5), reason: '红底上的字');
      });

      test('浅色${connected ? '已连接' : '未连接'}：不变', () {
        final t = AppTone.resolve(Brightness.light, connected: connected);
        expect(identical(t.sheet(Brightness.light), t), isTrue);
      });
    }
  });

  test('深色：选中色比未连接时电源键的环暗；电源键的环和图标不跟着变', () {
    for (final connected in [false, true]) {
      final t = AppTone.resolve(Brightness.dark, connected: connected);
      expect(t.sel.computeLuminance(), lessThan(const Color(0xFFA4C5FE).computeLuminance()));
    }
    final off = AppTone.resolve(Brightness.dark, connected: false);
    expect(off.powerRing, const Color(0xFFA4C5FE));
    expect(off.onPower, const Color(0xFFA4C5FE));
    final on = AppTone.resolve(Brightness.dark, connected: true);
    expect(on.powerRing, const Color(0xFF599AFF));
  });

  test('桌面连上以后浅色更浅、深色更深；手机不变', () {
    double lum(Brightness b, bool desktop) =>
        AppTone.resolve(b, connected: true, desktop: desktop).card.computeLuminance();
    expect(lum(Brightness.light, true), greaterThan(lum(Brightness.light, false) + 0.05));
    expect(lum(Brightness.dark, true), lessThan(lum(Brightness.dark, false)));
    expect(AppTone.resolve(Brightness.light, connected: true, desktop: false).page, const Color(0xFFE1EDFF));
  });

  for (final MapEntry(key: name, value: t) in tones.entries) {
    final brightness = name.startsWith('深色') ? Brightness.dark : Brightness.light;
    final sheet = DesktopLook.sheet(t, brightness);

    test('$name：桌面的填充色（选中的行、输入框）在内容面上分得开，上面的字不低于 4.5:1', () {
      final fill = DesktopLook.fill(t);
      expect(contrast(fill, sheet), greaterThanOrEqualTo(1.15), reason: '填充对内容面');
      for (final (label, color) in [('灰字', t.mut), ('字', t.ink), ('选中的名字', t.sel)]) {
        expect(contrast(color, fill), greaterThanOrEqualTo(4.5), reason: label);
      }
      for (final (label, color) in [('快', t.fast), ('中', t.medium), ('慢', t.slow)]) {
        expect(contrast(color, fill), greaterThanOrEqualTo(4.5), reason: '延迟 $label');
      }
    });

    test('$name：桌面的焦点框在填充色和内容面上不低于 3:1', () {
      expect(contrast(t.sel, DesktopLook.fill(t)), greaterThanOrEqualTo(3.0));
      expect(contrast(t.sel, sheet), greaterThanOrEqualTo(3.0));
    });

    test('$name：状态带上的小字和红字不低于 4.5:1（带最深的地方是桌面的填充色；栏色上的小字也要够）', () {
      expect(contrast(Color.alphaBlend(DesktopLook.onBand(t), DesktopLook.fill(t)), DesktopLook.fill(t)), greaterThanOrEqualTo(4.5));
      expect(contrast(t.bad, DesktopLook.fill(t)), greaterThanOrEqualTo(4.5), reason: '红字');
      expect(contrast(t.sel, DesktopLook.fill(t)), greaterThanOrEqualTo(4.5), reason: '状态和订阅名');
      expect(contrast(Color.alphaBlend(DesktopLook.onBand(t), t.bar), t.bar), greaterThanOrEqualTo(4.5));
      expect(contrast(Color.alphaBlend(DesktopLook.onBand(t), t.card), t.card), greaterThanOrEqualTo(4.5));
    });

    test('$name：延迟三色在面板和页面上不低于 4.5:1', () {
      for (final (label, color) in [('快', t.fast), ('中', t.medium), ('慢', t.slow)]) {
        expect(contrast(color, t.card), greaterThanOrEqualTo(4.5), reason: '$label 对面板');
        expect(contrast(color, t.page), greaterThanOrEqualTo(4.5), reason: '$label 对页面');
      }
    });

    test('$name：选中底色上的延迟三色不低于 4.5:1', () {
      for (final (label, color) in [('快', t.fastOnSel), ('中', t.mediumOnSel), ('慢', t.slowOnSel)]) {
        expect(contrast(color, t.sel), greaterThanOrEqualTo(4.5), reason: label);
      }
    });

    test('$name：灰字和红字在面板上不低于 4.5:1', () {
      expect(contrast(t.mut, t.card), greaterThanOrEqualTo(4.5));
      expect(contrast(t.bad, t.card), greaterThanOrEqualTo(4.5));
    });

    test('$name：直接写在页面上的灰字和红字不低于 4.5:1', () {
      // 灰字：自动选节点的分组上方那句说明、日志的调试行、小标题。红字：「再点一次重试」
      expect(contrast(t.mut, t.page), greaterThanOrEqualTo(4.5), reason: '灰字对页面');
      expect(contrast(t.bad, t.page), greaterThanOrEqualTo(4.5), reason: '红字对页面');
    });

    test('$name：提示条（深底浅字）不低于 4.5:1', () {
      expect(contrast(t.page, t.ink), greaterThanOrEqualTo(4.5));
    });

    test('$name：选中底色上的字不低于 4.5:1（含 78% 的次要文字）', () {
      expect(contrast(t.onSel, t.sel), greaterThanOrEqualTo(4.5), reason: '选中的字');
      // 次要文字是选中字色的 78%，压在选中底色上：按实际混出来的颜色算
      final secondary = Color.alphaBlend(t.onSel.withValues(alpha: 0.78), t.sel);
      expect(contrast(secondary, t.sel), greaterThanOrEqualTo(4.5), reason: '选中的次要文字');
    });

    test('$name：选中底色和它周围的底色（面板、页面、栏）不低于 3:1', () {
      expect(contrast(t.sel, t.card), greaterThanOrEqualTo(3), reason: '对面板');
      expect(contrast(t.sel, t.page), greaterThanOrEqualTo(3), reason: '对页面');
      expect(contrast(t.sel, t.bar), greaterThanOrEqualTo(3), reason: '对栏');
    });

    test('$name：红色的确认键（删除）上的字不低于 4.5:1', () {
      expect(contrast(t.page, t.bad), greaterThanOrEqualTo(4.5));
    });
  }
}
