import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/main/shell_rig.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// 鼠标操作的平台：窗口的外框（侧栏和顶条）连上时是一整块深蓝，内容是上面的一张面。
void main() {
  for (final brightness in Brightness.values) {
    for (final connected in [false, true]) {
      final name = '${brightness.name}，${connected ? '已连接' : '未连接'}';
      final look = DesktopTone.resolve(brightness, connected: connected);
      final frame = look.frame;
      final colors = WindowFrame.colors(brightness, connected: connected);

      test('$name：外框最亮的地方，上面的字也不低于 4.5:1，选中的那一项同样', () {
        for (final ground in colors) {
          final picked = Color.alphaBlend(look.slab, ground);
          for (final (label, color) in [('字', frame.ink), ('小字', frame.mut)]) {
            expect(_contrast(color, ground), greaterThanOrEqualTo(4.5), reason: label);
          }
          expect(_contrast(frame.sel, picked), greaterThanOrEqualTo(4.5), reason: '选中的那一项');
          // 失败原因只在没连上时写
          if (!connected) expect(_contrast(frame.bad, ground), greaterThanOrEqualTo(4.5), reason: '红字');
        }
      });

      test('$name：内容面和外框分得开；浅色是近白的面', () {
        final sheet = DesktopLook.sheet(AppTone.resolve(brightness, connected: connected, desktop: true), brightness);
        if (brightness == Brightness.light) {
          expect(sheet.computeLuminance(), greaterThan(0.97));
        } else {
          expect(sheet.computeLuminance(), lessThan(0.02));
        }
      });

      test('$name：网速线和「已连接」的蓝在内容面上看得清', () {
        final sheet = DesktopLook.sheet(AppTone.resolve(brightness, connected: connected, desktop: true), brightness);
        // 「已连接」是小字，按文字的标准
        expect(_contrast(look.accent, sheet), greaterThanOrEqualTo(4.5));
      });
    }
  }

  test('深色主题：内容面和顶条的底色很近，中间那条细线看得出来', () {
    for (final connected in [false, true]) {
      final tone = AppTone.resolve(Brightness.dark, connected: connected, desktop: true);
      final sheet = DesktopLook.sheet(tone, Brightness.dark);
      final line = Color.alphaBlend(DesktopLook.sheetLine(tone).color, sheet);
      for (final ground in [sheet, WindowFrame.colors(Brightness.dark, connected: connected).last]) {
        expect(_contrast(line, ground), greaterThanOrEqualTo(1.6), reason: '$connected');
      }
    }
  });

  test('连上时两种主题的外框都是深蓝；没连上时浅色主题是浅灰，深色主题是深灰', () {
    for (final brightness in Brightness.values) {
      for (final c in WindowFrame.colors(brightness, connected: true)) {
        expect(c.computeLuminance(), lessThan(0.06), reason: brightness.name);
      }
    }
    for (final c in WindowFrame.colors(Brightness.light, connected: false)) {
      expect(c.computeLuminance(), greaterThan(0.5));
    }
    for (final c in WindowFrame.colors(Brightness.dark, connected: false)) {
      expect(c.computeLuminance(), lessThan(0.1));
    }
  });

  test('正在连接：开关和它外面那一圈不低于 3:1，焦点框同样', () {
    for (final brightness in Brightness.values) {
      final frame = DesktopTone.resolve(brightness, connected: false).frame;
      final halo = WindowFrame.halo(brightness).first;
      expect(_contrast(frame.power, halo), greaterThanOrEqualTo(3), reason: '${brightness.name} 轨道');
      expect(_contrast(frame.sel, halo), greaterThanOrEqualTo(3), reason: '${brightness.name} 焦点框');
    }
  });

  test('连上时侧栏选中的一项比外框亮一档：看得出是哪一项，又比连接开关安静', () {
    for (final brightness in Brightness.values) {
      final look = DesktopTone.resolve(brightness, connected: true);
      for (final ground in WindowFrame.colors(brightness, connected: true)) {
        final picked = Color.alphaBlend(look.slab, ground);
        expect(_contrast(picked, ground), greaterThanOrEqualTo(1.5), reason: '${brightness.name} 看得出来');
        expect(_contrast(picked, ground), lessThan(_contrast(look.frame.power, ground) / 1.5), reason: '${brightness.name} 比开关安静');
      }
    }
  });

  test('深色主题没连上：侧栏选中的一项和外框、和鼠标停着的一项都分得开，外框上下深浅不同也一样', () {
    final look = DesktopTone.resolve(Brightness.dark, connected: false);
    for (final ground in WindowFrame.colors(Brightness.dark, connected: false)) {
      final picked = Color.alphaBlend(look.slab, ground), hovered = Color.alphaBlend(look.frame.card, ground);
      expect(_contrast(picked, ground), greaterThanOrEqualTo(1.5), reason: '和外框 $ground');
      expect(_contrast(picked, hovered), greaterThanOrEqualTo(1.2), reason: '和鼠标停着的 $ground');
    }
  });

  test('连接和断开时，选中的那一块从一种深浅平稳地变到另一种，中途不比两头都亮', () {
    for (final brightness in Brightness.values) {
      final off = DesktopTone.resolve(brightness, connected: false), on = DesktopTone.resolve(brightness, connected: true);
      double light(DesktopTone tone, Color ground) => Color.alphaBlend(tone.slab, ground).computeLuminance();
      for (final (from, to) in [(off, on), (on, off)]) {
        for (final connected in [false, true]) {
          final ground = WindowFrame.colors(brightness, connected: connected).last;
          final most = math.max(light(off, ground), light(on, ground)) + 0.005;
          for (var t = 0.1; t < 1; t += 0.1) {
            expect(light(from.lerp(to, t), ground), lessThanOrEqualTo(most), reason: '${brightness.name} $t');
          }
        }
      }
    }
  });

  test('连上时外框是一整片深蓝：上下深浅相近，最暗的地方也看得出是蓝的', () {
    for (final brightness in Brightness.values) {
      final colors = WindowFrame.colors(brightness, connected: true);
      expect(_contrast(colors.first, colors.last), lessThan(1.35), reason: brightness.name);
      for (final c in colors) {
        expect(c.b, greaterThan(0.2), reason: brightness.name);
        expect(c.b, greaterThan(c.r * 3), reason: brightness.name);
      }
    }
  });

  test('连接和断开时，选中的底、细边和曲线的尾色一起渐变', () {
    final off = DesktopTone.resolve(Brightness.light, connected: false);
    final on = DesktopTone.resolve(Brightness.light, connected: true);
    final half = off.lerp(on, 0.5);
    expect(half.slab, Color.lerp(off.slab, on.slab, 0.5));
    expect(half.slabLine, Color.lerp(off.slabLine, on.slabLine, 0.5));
    expect(half.trail, Color.lerp(off.trail, on.trail, 0.5));
  });

  test('连接开关：关着的轨道和外框、和白的滑块都不低于 3:1；开着的轨道和外框同样', () {
    for (final brightness in Brightness.values) {
      for (final ground in WindowFrame.colors(brightness, connected: false)) {
        final track = Color.alphaBlend(WindowFrame.switchOff(brightness), ground);
        expect(_contrast(track, ground), greaterThanOrEqualTo(3), reason: brightness.name);
        expect(_contrast(const Color(0xFFFFFFFF), track), greaterThanOrEqualTo(3), reason: brightness.name);
        final bad = DesktopTone.resolve(brightness, connected: false).frame.bad;
        final failed = Color.alphaBlend(WindowFrame.switchFailed(brightness, bad), ground);
        expect(_contrast(failed, ground), greaterThanOrEqualTo(3), reason: '${brightness.name} 失败的轨道');
        expect(_contrast(const Color(0xFFFFFFFF), failed), greaterThanOrEqualTo(3), reason: '${brightness.name} 失败的滑块');
      }
      final on = DesktopTone.resolve(brightness, connected: true).frame;
      for (final ground in WindowFrame.colors(brightness, connected: true)) {
        expect(_contrast(on.power, ground), greaterThanOrEqualTo(3), reason: brightness.name);
      }
      expect(_contrast(on.onPower, on.power), greaterThanOrEqualTo(3), reason: '${brightness.name} 滑块和轨道');
      // 状态圆点
      final off = DesktopTone.resolve(brightness, connected: false).frame;
      for (final ground in WindowFrame.colors(brightness, connected: false)) {
        expect(_contrast(off.dot, ground), greaterThanOrEqualTo(3), reason: '${brightness.name} 没连上的圆点');
      }
    }
  });

  test('连上是蓝的，没连上是灰的：两种外框一眼分得开', () {
    for (final brightness in Brightness.values) {
      double blue(Color c) => HSLColor.fromColor(c).saturation;
      final on = WindowFrame.colors(brightness, connected: true).first;
      final off = WindowFrame.colors(brightness, connected: false).last;
      expect(blue(on), greaterThan(blue(off) + 0.2), reason: brightness.name);
    }
  });

  testWidgets('侧栏在外框上：选中的一项是一块白，深蓝的字，不是实心深蓝；触控的平台照旧', (tester) async {
    for (final (platform, onFrame) in [
      (TargetPlatform.windows, true),
      (TargetPlatform.macOS, true),
      (TargetPlatform.android, false),
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      final rig = ShellRig();
      addTearDown(rig.dispose);
      try {
        await rig.pump(tester, width: 1000);
        final slab =
            tester.widget<CustomPaint>(find.byKey(const ValueKey('slide-grid-slab'))).painter! as SlideSlabPainter;
        final light = AppTone.resolve(Brightness.light, connected: false);
        Color ink(String label) => DefaultTextStyle.of(tester.element(find.text(label).first)).style.color!;
        expect(slab.color, onFrame ? DesktopTone.resolve(Brightness.light, connected: false).slab : light.sel, reason: '$platform');
        expect(ink('主页'), onFrame ? light.sel : light.onSel, reason: '$platform');
        expect(ink('节点'), light.ink, reason: '$platform');
        // 内容面里仍是原来的色调
        expect(AppTone.of(tester.element(find.byKey(pageBodyKey))).ink, light.ink);
      } finally {
        debugDefaultTargetPlatformOverride = null;
        await tester.pumpWidget(const SizedBox());
      }
    }
  });

  testWidgets('连上：侧栏的字是白的，开关是蓝的轨道、白的滑块；正在连接时开关是品牌蓝', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final rig = ShellRig();
    addTearDown(rig.dispose);
    try {
      const white = Color(0xFFFFFFFF);
      Color? track() =>
          (tester.widget<AnimatedContainer>(find.byKey(const ValueKey('connect-switch-track'))).decoration!
                  as ShapeDecoration)
              .color;
      Color ink(String label) => DefaultTextStyle.of(tester.element(find.text(label).first)).style.color!;
      rig.vpn.push(const VpnState(proxyState: ProxyStarted()));
      await rig.pump(tester, width: 1000, theme: appTheme(Brightness.light, connected: true));
      final on = DesktopTone.resolve(Brightness.light, connected: true);
      expect(HSLColor.fromColor(track()!).hue, closeTo(HSLColor.fromColor(AppTone.brand).hue, 3));
      expect(on.frame.onPower, white);
      expect(ink('主页'), white);
      expect(ink('节点'), white);
      final slab = tester.widget<CustomPaint>(find.byKey(const ValueKey('slide-grid-slab'))).painter! as SlideSlabPainter;
      expect(slab.color, on.slab);
      await tester.pumpWidget(const SizedBox());
      rig.vpn.push(const VpnState(proxyState: ProxyStarting()));
      await rig.pump(tester, width: 1000);
      expect(track(), AppTone.brand);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      await tester.pumpWidget(const SizedBox());
    }
  });
}
