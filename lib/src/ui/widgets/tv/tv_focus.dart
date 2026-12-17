import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_style.dart';

/// TV 上一块能拿焦点的面：底色、形状，拿到焦点时外面一圈框并放大一点。
///
/// 底色说状态（[selected] 是深蓝），外框说焦点（正文色，隔开一圈页面底色画在块外），
/// 两者可以同时出现，互不遮盖。见 [TvStyle]。
///
/// 只管画，不管焦点：焦点由外面的 `FocusableActionDetector` 之类的部件持有，[focused] 由它传进来。
class TvSurface extends StatelessWidget {
  const TvSurface({
    super.key,
    required this.focused,
    required this.child,
    this.selected = false,
    this.capsule = false,
    this.color,
    this.padding = EdgeInsets.zero,
    this.minHeight = 0,
    this.lift = true,
    this.primary = false,
  });

  final bool focused;
  final Widget child;
  final bool selected;

  /// 这一页的主要动作（例如「重试」）：和选中一样是深蓝底。每页最多一个。
  final bool primary;

  /// 一行高的东西画成胶囊；多行的块是 [TvStyle.radius] 的圆角。
  final bool capsule;

  /// 底色。不给时是面板色；[selected] 时一律是深蓝。
  final Color? color;
  final EdgeInsetsGeometry padding;
  final double minHeight;

  /// 拿到焦点时放大。很宽、紧贴滚动区边缘的块可以关掉，只留外框。
  final bool lift;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final dark = selected || primary;
    final fill = dark ? tone.sel : (color ?? tone.card);
    final ink = dark ? tone.onSel : tone.ink;
    final body = CustomPaint(
      painter: _FillPainter(color: fill, capsule: capsule),
      foregroundPainter: _RingPainter(color: focused ? tone.ink : null, capsule: capsule),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: padding,
          child: IconTheme.merge(
            data: IconThemeData(color: ink),
            child: DefaultTextStyle.merge(style: TextStyle(color: ink), child: child),
          ),
        ),
      ),
    );
    return TweenAnimationBuilder<double>(
      tween: Tween(end: focused && lift ? TvStyle.focusLift : 0),
      duration: still ? Duration.zero : Motion.press,
      curve: Motion.slide,
      builder: (context, grow, child) => TvLift(grow: grow, child: child!),
      child: body,
    );
  }
}

/// 以自己的中心等比放大，宽度每边多出 [grow]。放大多少按排版后自己的实际宽度算，
/// 所以不管外面给的约束多宽，各种大小的块放大后多出的边都一样宽。
class TvLift extends SingleChildRenderObjectWidget {
  const TvLift({super.key, required this.grow, super.child});

  final double grow;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderTvLift(grow);

  @override
  void updateRenderObject(BuildContext context, RenderTvLift renderObject) => renderObject.grow = grow;
}

class RenderTvLift extends RenderProxyBox {
  RenderTvLift(this._grow);

  double _grow;
  set grow(double v) {
    if (v == _grow) return;
    _grow = v;
    markNeedsPaint();
  }

  double get _scale => _grow <= 0 || size.width <= 0 ? 1 : 1 + 2 * _grow / size.width;

  Matrix4 get _transform {
    final c = size.center(Offset.zero);
    return Matrix4.identity()
      ..translateByDouble(c.dx, c.dy, 0, 1)
      ..scaleByDouble(_scale, _scale, 1, 1)
      ..translateByDouble(-c.dx, -c.dy, 0, 1);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    if (_scale == 1) {
      layer = null;
      context.paintChild(child!, offset);
      return;
    }
    layer = context.pushTransform(needsCompositing, offset, _transform, super.paint, oldLayer: layer as TransformLayer?);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    if (_scale != 1) transform.multiply(_transform);
  }
}

class _FillPainter extends CustomPainter {
  _FillPainter({required this.color, required this.capsule});

  final Color color;
  final bool capsule;

  @override
  void paint(Canvas canvas, Size size) {
    final r = TvStyle.cornerFor(size, capsule: capsule);
    canvas.drawRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(r)), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FillPainter old) => old.color != color || old.capsule != capsule;
}

/// 块外面的焦点框：离块边缘 [TvStyle.focusRingGap]，宽 [TvStyle.focusRingWidth]，形状跟着块走。
class _RingPainter extends CustomPainter {
  _RingPainter({required this.color, required this.capsule});

  /// null 表示没有焦点，不画。
  final Color? color;
  final bool capsule;

  @override
  void paint(Canvas canvas, Size size) {
    final c = color;
    if (c == null) return;
    const out = TvStyle.focusRingGap + TvStyle.focusRingWidth / 2;
    final r = TvStyle.cornerFor(size, capsule: capsule) + out;
    final rect = (Offset.zero & size).inflate(out);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(r)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = TvStyle.focusRingWidth
        ..color = c,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color || old.capsule != capsule;
}

/// 给自己带焦点、自己画样子的控件（例如复选框的一行）在外面画同样的焦点框：
/// 里面有东西拿到焦点时画框并放大。自己不拿焦点，不进方向遍历。
class TvFocusWatch extends StatefulWidget {
  const TvFocusWatch({super.key, required this.child, this.capsule = true, this.color});

  final Widget child;
  final bool capsule;

  /// 底色；不给时透明（控件自己有底色或不需要底色）。
  final Color? color;

  @override
  State<TvFocusWatch> createState() => _TvFocusWatchState();
}

class _TvFocusWatchState extends State<TvFocusWatch> {
  bool _has = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (v) {
        if (mounted && _has != v) setState(() => _has = v);
      },
      child: TvSurface(
        focused: _has,
        capsule: widget.capsule,
        color: widget.color ?? const Color(0x00000000),
        child: widget.child,
      ),
    );
  }
}

/// 画一圈焦点框：给自己画底色和形状的部件用（例如主页的电源键），[size] 是它自己的大小。
void paintTvFocusRing(Canvas canvas, Size size, Color color, {bool capsule = true}) =>
    _RingPainter(color: color, capsule: capsule).paint(canvas, size);
