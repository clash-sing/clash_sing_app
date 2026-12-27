import 'dart:ui' as ui;

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上窗口的外框：侧栏和窗口顶条底下的那一层。内容面是盖在它上面的一张纸。
///
/// 连没连上由外框说：连上时两种主题都是一整片深蓝，从连接开关那里铺开，开关附近略亮；没连上是带一点蓝的灰，
/// 浅色主题是浅的，深色主题是深的。
abstract final class WindowFrame {
  static const _lightOn = [Color(0xFF0F2F70), Color(0xFF0C2860), Color(0xFF0A2356), Color(0xFF08204F)];
  static const _darkOn = [Color(0xFF0E2757), Color(0xFF0B2049), Color(0xFF091B3F), Color(0xFF081838)];
  static const _lightOff = [Color(0xFFEEF1F6), Color(0xFFE5EAF1)];
  static const _darkOff = [Color(0xFF11151E), Color(0xFF1A202D)];
  static const _lightHalo = [Color(0xFFAACBFE), Color(0xFFC4DBFE), Color(0xFFD8E7FE), Color(0xFFE2EDFF)];

  /// 正在连接时开关四周那一圈的颜色，从开关向外。浅色主题用淡蓝：这时外框还是浅的，字是深的、
  /// 开关是蓝的，和连上以后的深蓝配不到一起。深色主题的外框本来就是深的，直接用连上以后的那一组。
  static List<Color> halo(Brightness brightness) => brightness == Brightness.light ? _lightHalo : _darkOn;

  /// 关着的连接开关的轨道：和外框、和白的滑块都不低于 3:1，这颗最要紧的控件要看得出形状。
  static Color switchOff(Brightness brightness) =>
      brightness == Brightness.light ? const Color(0xFF757D8A) : const Color(0x61FFFFFF);

  /// 连接失败时的轨道：[switchOff] 上盖一层报警红 [bad]。深色主题的报警红很浅，盖得少一些，白的滑块才看得清。
  static Color switchFailed(Brightness brightness, Color bad) =>
      Color.alphaBlend(bad.withValues(alpha: brightness == Brightness.light ? 0.6 : 0.4), switchOff(brightness));

  /// 外框的颜色。连上：从连接开关向外；没连上：从上往下。
  static List<Color> colors(Brightness brightness, {required bool connected}) => switch ((brightness, connected)) {
    (Brightness.light, true) => _lightOn,
    (Brightness.light, false) => _lightOff,
    (Brightness.dark, true) => _darkOn,
    (Brightness.dark, false) => _darkOff,
  };

  /// 铺满 [window] 的外框底色。[center] 是连接开关的中心：连上时最亮的地方在那里。
  /// [tint]：0 是正在连接时那一圈的颜色（[halo]），1 是连上以后的颜色，中间是从一种变到另一种。
  static Shader shader(
    Brightness brightness, {
    required bool connected,
    required Rect window,
    required Offset center,
    double tint = 1,
  }) {
    final list = colors(brightness, connected: connected);
    if (!connected) {
      return LinearGradient(
        begin: const Alignment(-0.17, -1),
        end: const Alignment(0.17, 1),
        colors: list,
      ).createShader(window);
    }
    final from = halo(brightness);
    // 竖着长一些的椭圆：光顺着侧栏往上走，不往内容面那边摊开
    const rx = 420.0, ry = 460.0;
    final stretch = Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(1, ry / rx, 1, 1);
    return ui.Gradient.radial(
      Offset.zero,
      rx,
      [for (var i = 0; i < list.length; i++) Color.lerp(from[i], list[i], tint)!],
      const [0.0, 0.38, 0.78, 1.0],
      TileMode.clamp,
      stretch.storage,
    );
  }
}

/// 鼠标操作的平台自己的一组颜色，和 [AppTone] 一起挂在主题上，连接和断开时一起渐变。
class DesktopTone extends ThemeExtension<DesktopTone> {
  const DesktopTone({
    required this.frame,
    required this.accent,
    required this.trail,
    required this.slab,
    required this.slabLine,
  });

  /// 画在外框上的东西用的色调。
  final AppTone frame;

  /// 网速曲线、内容面上「已连接」三个字。已连接时是品牌蓝，没连接时和选中同色：蓝只说「连着」。
  final Color accent;

  /// 网速曲线旧的那一头：线从这个颜色过渡到 [accent]。
  final Color trail;

  /// 外框上选中的那一项的底和细边。连上时是比外框亮一档的同一种蓝，不用品牌蓝：鲜亮的蓝只留给连接开关。
  /// 没连上时浅色是一块白，深色是亮一些的蓝灰
  /// （不透明：半透明的白在换颜色的中途会先变亮再变暗）。
  final Color slab;
  final Color slabLine;

  static DesktopTone of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<DesktopTone>() ?? resolve(theme.brightness, connected: false);
  }

  /// 画在外框上的东西此刻用哪一组：深蓝从窗口下边盖到了哪里（[FrameCover]），就变到哪里。
  /// 不跟着主题渐变：深蓝铺开比主题慢，先变白的话，有几帧是白字压在浅底上。
  /// 外面没有 [FrameCover] 时用主题上的。
  static DesktopTone onFrame(BuildContext context, double Function(FrameCover cover) share) {
    final cover = FrameCover.maybeOf(context);
    if (cover == null) return of(context);
    final brightness = Theme.of(context).brightness;
    final t = share(cover);
    if (t <= 0 || t >= 1) return resolve(brightness, connected: t >= 1);
    return resolve(brightness, connected: false).lerp(resolve(brightness, connected: true), t);
  }

  static DesktopTone resolve(Brightness brightness, {required bool connected}) {
    final base = AppTone.resolve(brightness, connected: connected, desktop: true);
    if (connected) {
      return DesktopTone(
        // 连上以后外框在两种主题里都是深蓝：上面的字、圆点、报警色都用深色主题的那一套
        frame: _frame(
          AppTone.resolve(Brightness.dark, connected: true, desktop: true),
          light: false,
          page: WindowFrame.colors(brightness, connected: true).first,
          mut: const Color(0xFFCBDFFE),
          dot: const Color(0xFF599AFF),
        ),
        accent: base.power,
        trail: brightness == Brightness.light ? const Color(0xFF19A9C9) : const Color(0xFF37C6DC),
        slab: brightness == Brightness.light ? const Color(0xFF27509B) : const Color(0xFF224482),
        slabLine: const Color(0x0027509B),
      );
    }
    final light = brightness == Brightness.light;
    return DesktopTone(
      frame: _frame(
        base,
        light: light,
        page: WindowFrame.colors(brightness, connected: false).last,
        mut: light ? const Color(0xFF495262) : const Color(0xFFB7C1D0),
        dot: light ? const Color(0xFF7C8492) : const Color(0xFF8B98AF),
      ),
      accent: base.sel,
      trail: base.sel,
      slab: light ? const Color(0xB8FFFFFF) : const Color(0xFF2E3647),
      slabLine: light ? const Color(0x0F051A48) : const Color(0x1AFFFFFF),
    );
  }

  /// [light]：外框是浅的（浅色主题没连上）。[page] 是字压在上面最难看清的那一处底色。
  static AppTone _frame(
    AppTone base, {
    required bool light,
    required Color page,
    required Color mut,
    required Color dot,
  }) {
    const white = Color(0xFFFFFFFF);
    return AppTone(
      page: page,
      // 鼠标停着的底
      card: light ? const Color(0x70FFFFFF) : const Color(0x14FFFFFF),
      bar: light ? const Color(0x70FFFFFF) : const Color(0x14FFFFFF),
      ink: light ? const Color(0xFF181C23) : white,
      mut: mut,
      sel: light ? base.sel : white,
      onSel: light ? base.onSel : const Color(0xFF1E4FA8),
      track: light ? const Color(0x21051A48) : const Color(0x29FFFFFF),
      // 开着的连接开关：蓝的轨道，白的滑块。深的外框上用亮一些的同一种蓝，品牌蓝在那里不够 3:1
      power: light ? AppTone.brand : const Color(0xFF2F7BF0),
      onPower: white,
      powerRing: light ? AppTone.brand : white,
      dot: dot,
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
  DesktopTone lerp(covariant ThemeExtension<DesktopTone>? other, double t) {
    if (other is! DesktopTone) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return DesktopTone(
      frame: frame.lerp(other.frame, t),
      accent: c(accent, other.accent),
      trail: c(trail, other.trail),
      slab: c(slab, other.slab),
      slabLine: c(slabLine, other.slabLine),
    );
  }
}

/// 连上以后的深蓝此刻把外框盖住了多少，铺开和收回时每一帧都变。由 [WindowWash] 提供。
class FrameCover extends InheritedNotifier<Listenable> {
  const FrameCover({
    super.key,
    required super.notifier,
    required this.reach,
    required this.top,
    required this.covers,
    required super.child,
  });

  /// 深蓝那个圆从连接开关往外铺了多远；没有圆时是 0。
  final double Function() reach;

  /// 深蓝那个圆最高的一点离窗口上边多远；没有圆时是窗口的高。
  final double Function() top;

  /// 离窗口右上角这么远的一点有没有被盖住。
  final bool Function(Offset fromTopRight) covers;

  static FrameCover? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<FrameCover>();
}

/// 包住侧栏：里面的 [AppTone.of] 和 [DesktopTone.of] 取到的是外框此刻的那一组色调。触控的平台原样返回。
///
/// 侧栏底部紧挨着连接开关，深蓝最先到、最后走，和上面的导航不是同一时刻换颜色：
/// 那一块另外用 [OnWindowFrame.besideSwitch] 包一层。
class OnWindowFrame extends StatelessWidget {
  const OnWindowFrame({super.key, required this.child}) : _share = _nav;
  const OnWindowFrame.besideSwitch({super.key, required this.child}) : _share = _word;

  final Widget child;

  /// 深蓝经过这一块经过了几成。
  final double Function(FrameCover cover) _share;

  /// 深蓝从下往上经过导航和标志（[_navBottom] 到 [_navTop]）的时候，字一起从深变白。
  static double _nav(FrameCover cover) => ((_navBottom - cover.top()) / (_navBottom - _navTop)).clamp(0.0, 1.0);

  /// 状态词离开关的中心 100 到 150。
  static double _word(FrameCover cover) => ((cover.reach() - 100) / 50).clamp(0.0, 1.0);

  static const double _navTop = 60;
  static const double _navBottom = 390;

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) return child;
    final theme = Theme.of(context);
    final tone = DesktopTone.onFrame(context, _share);
    return Theme(
      data: theme.copyWith(
        // 导航放不下时的滚动条：默认按主题的明暗取色，浅色主题连上以后是深色压在深蓝上。
        // 一直画着：默认只在滚动时出现，看不出下面还有几项
        scrollbarTheme: ScrollbarThemeData(
          thumbVisibility: const WidgetStatePropertyAll(true),
          thumbColor: WidgetStateProperty.resolveWith(
            (states) => tone.frame.ink.withValues(
              alpha: states.contains(WidgetState.hovered) || states.contains(WidgetState.dragged) ? 0.65 : 0.5,
            ),
          ),
        ),
        extensions: [
          for (final e in theme.extensions.values)
            if (e is! AppTone && e is! DesktopTone) e,
          tone.frame,
          tone,
        ],
      ),
      child: child,
    );
  }
}
