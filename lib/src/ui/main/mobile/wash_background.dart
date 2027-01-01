import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/window_wash.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:material_ui/material_ui.dart';

/// 页面底色：连上的时候，品牌蓝从电源键的位置铺满整页；断开时收回去。
///
/// 连接中先冒出一小圈停住，等结果。系统里关了动画时改成整页渐变。
///
/// 鼠标操作的平台上底色由窗口最底下的 [WindowWash] 画（要盖到窗口的顶条），这里只把阶段和位置
/// 交给它。
class WashBackground extends StatefulWidget {
  const WashBackground({
    super.key,
    required this.phase,
    required this.origin,
    required this.child,
    this.halo = _powerHalo,
    this.sidebar = 0,
  });

  static const double _powerHalo = 74;

  final ConnectionPhase phase;

  /// 电源键中心离右边和下边的距离。
  final Offset origin;

  /// 连接中那一小圈的半径（逻辑像素）：要比电源键大一圈才看得见。
  final double halo;

  /// 侧栏多宽。只有鼠标操作的平台用它。
  final double sidebar;
  final Widget child;

  @override
  State<WashBackground> createState() => _WashBackgroundState();
}

class _WashBackgroundState extends State<WashBackground> with SingleTickerProviderStateMixin {
  /// 圆的半径占「铺满所需半径」的比例：0 是没有，1 是铺满。
  late final AnimationController _c = AnimationController(vsync: this, value: _target(widget.phase));

  double _full = 1000;

  double _target(ConnectionPhase p) => switch (p) {
    ConnectionPhase.connected => 1,
    ConnectionPhase.connecting => widget.halo / _full,
    _ => 0,
  };

  @override
  void didUpdateWidget(WashBackground old) {
    super.didUpdateWidget(old);
    if (old.phase == widget.phase) return;
    final to = _target(widget.phase);
    final (duration, curve) = switch (widget.phase) {
      ConnectionPhase.connected => (Motion.washIn, Motion.arrive),
      ConnectionPhase.connecting => (Motion.halo, Motion.arrive),
      _ => (Motion.washOut, Motion.slide),
    };
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = to;
    } else {
      _c.animateTo(to, duration: duration, curve: curve);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (isDesktopPlatform) {
      return WindowWashSource(phase: widget.phase, origin: widget.origin, sidebar: widget.sidebar, child: widget.child);
    }
    final brightness = Theme.of(context).brightness;
    final off = AppTone.resolve(brightness, connected: false).page;
    final on = AppTone.resolve(brightness, connected: true).page;
    final still = MediaQuery.disableAnimationsOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        _full = math.sqrt(box.maxWidth * box.maxWidth + box.maxHeight * box.maxHeight);
        return Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: off),
            if (still)
              AnimatedOpacity(
                opacity: widget.phase == ConnectionPhase.connected ? 1 : 0,
                duration: const Duration(milliseconds: 240),
                child: ColoredBox(color: on),
              )
            else
              RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (context, _) => CustomPaint(
                    painter: _WashPainter(
                      radius: _c.value * _full,
                      color: on,
                      center: Offset(box.maxWidth - widget.origin.dx, box.maxHeight - widget.origin.dy),
                    ),
                  ),
                ),
              ),
            widget.child,
          ],
        );
      },
    );
  }
}

class _WashPainter extends CustomPainter {
  _WashPainter({required this.radius, required this.color, required this.center});

  final double radius;
  final Color color;
  final Offset center;

  @override
  void paint(Canvas canvas, Size size) {
    if (radius <= 0) return;
    canvas.drawCircle(center, radius, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_WashPainter old) => old.radius != radius || old.color != color || old.center != center;
}
