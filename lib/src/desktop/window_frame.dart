import 'dart:ui' as ui;

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上窗口的外框：侧栏和窗口顶条底下的那一层。内容面是盖在它上面的一张纸。
///
/// 连没连上由外框说：连上是从连接开关那里亮起来的蓝，没连上是带一点蓝的灰。
/// 浅色主题是淡的底、深的字，深色主题是深的底、白的字：明暗一眼分得开。
abstract final class WindowFrame {
  static const _lightOn = [Color(0xFFB4C7FF), Color(0xFFCBD8FF), Color(0xFFDDE5FF), Color(0xFFE6ECFF)];
  static const _darkOn = [Color(0xFF213F8E), Color(0xFF172F6C), Color(0xFF0B1C48), Color(0xFF071335)];
  static const _lightOff = [Color(0xFFEFF1F6), Color(0xFFE6E9F1)];
  static const _darkOff = [Color(0xFF12151E), Color(0xFF1B202D)];

  /// 外框上选中的那一项的底和细边：浅色是一块白，深色是淡淡的一块亮。实心的深蓝留给内容面。
  static Color slab(Brightness brightness) =>
      brightness == Brightness.light ? const Color(0xB8FFFFFF) : const Color(0x26FFFFFF);
  static Color slabLine(Brightness brightness) =>
      brightness == Brightness.light ? const Color(0x0F051A48) : const Color(0x1AFFFFFF);

  /// 关着的连接开关的轨道：和外框、和白的滑块都不低于 3:1，这颗最要紧的控件要看得出形状。
  static Color switchOff(Brightness brightness) =>
      brightness == Brightness.light ? const Color(0xFF777C8A) : const Color(0x61FFFFFF);

  /// 外框的颜色。连上：从连接开关向外；没连上：从上往下。
  static List<Color> colors(Brightness brightness, {required bool connected}) => switch ((brightness, connected)) {
    (Brightness.light, true) => _lightOn,
    (Brightness.light, false) => _lightOff,
    (Brightness.dark, true) => _darkOn,
    (Brightness.dark, false) => _darkOff,
  };

  /// 铺满 [window] 的外框底色。[center] 是连接开关的中心：连上时最亮的地方在那里。
  static Shader shader(Brightness brightness, {required bool connected, required Rect window, required Offset center}) {
    final list = colors(brightness, connected: connected);
    if (!connected) {
      return LinearGradient(
        begin: const Alignment(-0.17, -1),
        end: const Alignment(0.17, 1),
        colors: list,
      ).createShader(window);
    }
    // 竖着长一些的椭圆：光顺着侧栏往上走，不往内容面那边摊开
    final (rx, ry, stops) = brightness == Brightness.light
        ? (440.0, 500.0, const [0.0, 0.36, 0.76, 1.0])
        : (420.0, 460.0, const [0.0, 0.38, 0.78, 1.0]);
    final stretch = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(1, ry / rx, 1, 1);
    return ui.Gradient.radial(Offset.zero, rx, list, stops, TileMode.clamp, stretch.storage);
  }
}

/// 鼠标操作的平台自己的一组颜色，和 [AppTone] 一起挂在主题上，连接和断开时一起渐变。
class DesktopTone extends ThemeExtension<DesktopTone> {
  const DesktopTone({required this.frame, required this.accent, required this.accentText});

  /// 画在外框上的东西用的色调。
  final AppTone frame;

  /// 网速曲线、订阅用量条。已连接时是品牌蓝，没连接时和选中同色：蓝只说「连着」。
  final Color accent;

  /// 内容面上「已连接」三个字。
  final Color accentText;

  static DesktopTone of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<DesktopTone>() ?? resolve(theme.brightness, connected: false);
  }

  static DesktopTone resolve(Brightness brightness, {required bool connected}) {
    final base = AppTone.resolve(brightness, connected: connected);
    final light = brightness == Brightness.light;
    final frame = _frame(base, light: light, connected: connected);
    if (!connected) return DesktopTone(frame: frame, accent: base.sel, accentText: base.sel);
    return DesktopTone(
      frame: frame,
      accent: light ? const Color(0xFF3A5FC4) : const Color(0xFF8CA4F0),
      accentText: light ? const Color(0xFF2449BE) : const Color(0xFF9DB4FF),
    );
  }

  static AppTone _frame(AppTone base, {required bool light, required bool connected}) {
    Color pick(Color lightOn, Color lightOff, Color darkOn, Color darkOff) =>
        light ? (connected ? lightOn : lightOff) : (connected ? darkOn : darkOff);
    const white = Color(0xFFFFFFFF);
    return AppTone(
      // 字压在上面最难看清的那一处底色
      page: pick(const Color(0xFFB4C7FF), const Color(0xFFE6E9F1), const Color(0xFF213F8E), const Color(0xFF1B202D)),
      // 鼠标停着的底
      card: light ? const Color(0x70FFFFFF) : const Color(0x14FFFFFF),
      bar: light ? const Color(0x70FFFFFF) : const Color(0x14FFFFFF),
      ink: pick(const Color(0xFF101A36), const Color(0xFF191B23), white, white),
      mut: pick(const Color(0xFF2F3D6B), const Color(0xFF4C5162), const Color(0xFFD3DCFF), const Color(0xFFB9C0D0)),
      sel: light ? base.sel : white,
      onSel: light ? base.onSel : const Color(0xFF2B4DA8),
      track: light ? const Color(0x21051A48) : const Color(0x29FFFFFF),
      // 开着的连接开关：轨道和滑块。正在连接时就是这个样子，所以没连上的那一组也一样
      power: light ? const Color(0xFF2449BE) : white,
      onPower: light ? white : const Color(0xFF2B4DA8),
      powerRing: light ? const Color(0xFF2449BE) : white,
      dot: pick(const Color(0xFF2449BE), const Color(0xFF868A99), const Color(0xFF7C9BFF), const Color(0xFF8E97AF)),
      bad: base.bad,
      scrim: base.scrim,
      shadow: base.shadow,
      fast: base.fast,
      medium: base.medium,
      slow: base.slow,
      fastOnSel: base.fastOnSel,
      mediumOnSel: base.mediumOnSel,
      slowOnSel: base.slowOnSel,
    );
  }

  @override
  DesktopTone copyWith() => this;

  @override
  DesktopTone lerp(covariant ThemeExtension<DesktopTone>? other, double t) => other is! DesktopTone
      ? this
      : DesktopTone(
          frame: frame.lerp(other.frame, t),
          accent: Color.lerp(accent, other.accent, t)!,
          accentText: Color.lerp(accentText, other.accentText, t)!,
        );
}

/// 包住画在外框上的东西：里面的 [AppTone.of] 取到的是外框的那一组色调。触控的平台原样返回。
class OnWindowFrame extends StatelessWidget {
  const OnWindowFrame({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) return child;
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        extensions: [
          for (final e in theme.extensions.values)
            if (e is! AppTone) e,
          DesktopTone.of(context).frame,
        ],
      ),
      child: child,
    );
  }
}
