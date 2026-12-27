import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// OKLCH 的彩度和色相（度）。
({double chroma, double hue}) oklch(Color c) {
  double lin(double v) => v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  double cbrt(double v) => math.pow(v, 1 / 3).toDouble();
  final r = lin(c.r), g = lin(c.g), b = lin(c.b);
  final l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  final x = 1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s;
  final y = 0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s;
  return (chroma: math.sqrt(x * x + y * y), hue: (math.atan2(y, x) * 180 / math.pi + 360) % 360);
}

/// 一组色调里除了红、琥珀、绿以外的颜色。
Map<String, Color> neutralsAndBlues(AppTone t) => {
  'page': t.page,
  'card': t.card,
  'bar': t.bar,
  'ink': t.ink,
  'mut': t.mut,
  'sel': t.sel,
  'onSel': t.onSel,
  'track': t.track,
  'power': t.power,
  'onPower': t.onPower,
  'powerRing': t.powerRing,
  'dot': t.dot,
  'scrim': t.scrim,
  'shadow': t.shadow,
};

void main() {
  for (final brightness in Brightness.values) {
    for (final connected in [false, true]) {
      final name = '${brightness == Brightness.light ? '浅色' : '深色'}${connected ? '已连接' : '未连接'}';
      test('$name：底色、灰和蓝都在品牌蓝的色相上，不偏紫', () {
        final desktop = DesktopTone.resolve(brightness, connected: connected);
        final colors = {
          ...neutralsAndBlues(AppTone.resolve(brightness, connected: connected)),
          for (final e in neutralsAndBlues(AppTone.resolve(brightness, connected: connected, desktop: true)).entries) '桌面 ${e.key}': e.value,
          for (final e in neutralsAndBlues(desktop.frame).entries) '外框 ${e.key}': e.value,
          '曲线和「已连接」': desktop.accent,
          '关着的开关': WindowFrame.switchOff(brightness),
          for (final (i, c) in WindowFrame.colors(brightness, connected: connected).indexed) '外框底 $i': c,
        };
        for (final MapEntry(:key, :value) in colors.entries) {
          final (:chroma, :hue) = oklch(value);
          // 只有纯黑和纯白（含半透明的）可以没有色相，灰要带蓝
          if (const {0x000000, 0xFFFFFF}.contains(value.toARGB32() & 0xFFFFFF)) continue;
          expect(chroma, greaterThan(0.001), reason: '$key $value 是没有色相的灰，要带品牌蓝的色相');
          // 很淡的灰，色值差 1 色相就差几度，放宽一点
          final slack = chroma < 0.04 ? 2 : 0;
          expect(hue, inInclusiveRange(257 - slack, 265 + slack), reason: '$key $value');
        }
      });
    }
  }

  for (final brightness in Brightness.values) {
    test('${brightness.name}：桌面的外框没连上只带一点蓝，连上是深蓝', () {
      double most(bool connected) => WindowFrame.colors(brightness, connected: connected).map((c) => oklch(c).chroma).reduce(math.max);
      double least(bool connected) => WindowFrame.colors(brightness, connected: connected).map((c) => oklch(c).chroma).reduce(math.min);
      expect(most(false), lessThan(least(true) * 0.6));
      expect(most(false), lessThan(most(true) * 0.25));
    });

    test('${brightness.name}：没连上的底色只带一点蓝，比连上的灰得多，单看底色也分得出连没连上', () {
      final off = AppTone.resolve(brightness, connected: false), on = AppTone.resolve(brightness, connected: true);
      for (final (label, a, b) in [
        ('page', off.page, on.page),
        ('card', off.card, on.card),
        ('bar', off.bar, on.bar),
      ]) {
        expect(oklch(a).chroma, lessThan(oklch(b).chroma * 0.3), reason: label);
      }
    });
  }

  test('浅色的「连接」只有一个蓝：手机的电源键和圆点，桌面的选中项、曲线和「已连接」；深蓝外框上的圆点用亮一档的', () {
    final phone = AppTone.resolve(Brightness.light, connected: true);
    final desktop = DesktopTone.resolve(Brightness.light, connected: true);
    expect(phone.power, const Color(0xFF1766E3));
    for (final (label, c) in [
      ('电源键的圈', phone.powerRing),
      ('手机的圆点', phone.dot),
      ('桌面的选中项', desktop.slab),
      ('曲线和「已连接」', desktop.accent),
    ]) {
      expect(c, phone.power, reason: label);
    }
    expect(desktop.frame.dot, AppTone.resolve(Brightness.dark, connected: true).dot);
  });

  test('深色的「连接」只有一个蓝：手机的电源键和圆点，桌面的圆点、曲线和「已连接」', () {
    final phone = AppTone.resolve(Brightness.dark, connected: true);
    final desktop = DesktopTone.resolve(Brightness.dark, connected: true);
    for (final (label, c) in [
      ('电源键的圈', phone.powerRing),
      ('手机的圆点', phone.dot),
      ('桌面的圆点', desktop.frame.dot),
      ('曲线和「已连接」', desktop.accent),
    ]) {
      expect(c, phone.power, reason: label);
    }
  });
}
