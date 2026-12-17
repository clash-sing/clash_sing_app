import 'dart:math' as math;

import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_style.dart';

/// TV 上一块能拿焦点的面：底色、形状，拿到焦点时里面一圈描边、底色略深，并放大一点。
///
/// 底色说状态（[selected] 是深蓝），描边说焦点（贴着块的边画在里面，形状跟着块的圆角走），
/// 两者可以同时出现：深蓝的块拿到焦点时，描边用深蓝上的字色。见 [TvStyle]。
///
/// 放大只在画的时候做（按块的中心），布局不变，旁边的块不被挤开；放大多少见 [TvStyle.focusGrow]。
///
/// 只管画，不管焦点：焦点由外面的 `FocusableActionDetector` 之类的部件持有，[focused] 由它传进来。
class TvSurface extends StatelessWidget {
  const TvSurface({
    super.key,
    required this.focused,
    required this.child,
    this.selected = false,
    this.capsule = false,
    this.radius,
    this.color,
    this.padding = EdgeInsets.zero,
    this.minHeight = 0,
    this.primary = false,
    this.growRoomX,
    this.grow = true,
  });

  /// 放大时左右每边最多多出多少。不给时单独的胶囊取 [TvStyle.focusGrowRoomY]（胶囊常常并排），
  /// 别的块（包括拼块里只有一行字的行）取 [TvStyle.focusGrowRoomX]。并排的块（节点网格）传块之间的缝。
  final double? growRoomX;

  /// 拿到焦点时放不放大。整块是一大片内容的（日志列表）不放大：放大以后字会糊、整片会晃。
  final bool grow;

  final bool focused;
  final Widget child;
  final bool selected;

  /// 这一页的主要动作（例如「重试」）：和选中一样是深蓝底。每页最多一个。
  final bool primary;

  /// 单独一行高的按钮画成胶囊。
  final bool capsule;

  /// 每个角的圆角（拼块的形状，由 `tileRadius` 算出）。不给时按 [capsule] 取胶囊或 [TvStyle.radius]。
  final BorderRadius? radius;

  /// 底色。不给时是面板色（拿到焦点时略深）；[selected] 时一律是深蓝。
  final Color? color;
  final EdgeInsetsGeometry padding;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final dark = selected || primary;
    final fill = dark ? tone.sel : (color ?? (focused ? tone.bar : tone.card));
    final ink = dark ? tone.onSel : tone.ink;
    final surface = CustomPaint(
      painter: _FillPainter(color: fill, radius: radius, capsule: capsule),
      foregroundPainter: _InnerRingPainter(
        color: focused ? ink : null,
        radius: radius,
        capsule: capsule,
        inset: dark ? TvStyle.focusInsetOnSel : 0,
      ),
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
    if (!grow) return surface;
    final still = MediaQuery.disableAnimationsOf(context);
    // 给了圆角（在一组拼块里）的一行不是胶囊的样子，按块放大
    final pill = capsule && radius == null;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: focused ? 1 : 0),
      duration: still ? Duration.zero : Motion.press,
      curve: Motion.slide,
      child: surface,
      builder: (context, t, child) => _Grow(
        t: t,
        scale: pill ? TvStyle.focusGrowCapsule : TvStyle.focusGrow,
        roomX: growRoomX ?? (pill ? TvStyle.focusGrowRoomY : TvStyle.focusGrowRoomX),
        roomY: TvStyle.focusGrowRoomY,
        child: child,
      ),
    );
  }
}

/// 拿到焦点时按中心放大子树（只在画的时候，布局不变）。
///
/// 放大倍数是 [scale]，再按块自己的大小收：每边多出来的左右不超过 [roomX]、上下不超过 [roomY]。
/// [t] 是过渡的进度（0 没放大，1 放大到位）。
class _Grow extends SingleChildRenderObjectWidget {
  const _Grow({required this.t, required this.scale, required this.roomX, required this.roomY, super.child});

  final double t;
  final double scale;
  final double roomX;
  final double roomY;

  @override
  _RenderGrow createRenderObject(BuildContext context) => _RenderGrow(t, scale, roomX, roomY);

  @override
  void updateRenderObject(BuildContext context, _RenderGrow renderObject) {
    renderObject
      ..t = t
      ..scale = scale
      ..roomX = roomX
      ..roomY = roomY;
  }
}

class _RenderGrow extends RenderProxyBox {
  _RenderGrow(this._t, this._scale, this._roomX, this._roomY);

  double _t;
  set t(double value) {
    if (value == _t) return;
    _t = value;
    markNeedsPaint();
  }

  double _scale;
  set scale(double value) {
    if (value == _scale) return;
    _scale = value;
    markNeedsPaint();
  }

  double _roomX;
  set roomX(double value) {
    if (value == _roomX) return;
    _roomX = value;
    markNeedsPaint();
  }

  double _roomY;
  set roomY(double value) {
    if (value == _roomY) return;
    _roomY = value;
    markNeedsPaint();
  }

  /// 现在放大多少倍
  double get _factor {
    if (_t == 0 || !hasSize || size.isEmpty) return 1;
    final full = math.min(_scale, math.min(1 + 2 * _roomX / size.width, 1 + 2 * _roomY / size.height));
    return 1 + (full - 1) * _t;
  }

  Matrix4 _transformFor(double factor) {
    final center = size.center(Offset.zero);
    return Matrix4.diagonal3Values(factor, factor, 1)
      ..setTranslationRaw(center.dx * (1 - factor), center.dy * (1 - factor), 0);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final factor = _factor;
    if (factor == 1 || child == null) {
      layer = null;
      super.paint(context, offset);
      return;
    }
    layer = context.pushTransform(
      needsCompositing,
      offset,
      _transformFor(factor),
      super.paint,
      oldLayer: layer is TransformLayer ? layer! as TransformLayer : null,
    );
  }

  /// 点击也按画出来的位置算：块里面的按钮放大后挪了一点，点它画出来的地方要点得到
  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final factor = _factor;
    if (factor == 1) return super.hitTestChildren(result, position: position);
    return result.addWithPaintTransform(
      transform: _transformFor(factor),
      position: position,
      hitTest: (result, position) => super.hitTestChildren(result, position: position),
    );
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final factor = _factor;
    if (factor != 1) transform.multiply(_transformFor(factor));
  }
}

/// 这一块的外形：给了每个角的圆角就按它，否则胶囊或单独一块的圆角。
RRect _shape(Size size, BorderRadius? radius, bool capsule) {
  final rect = Offset.zero & size;
  if (radius != null) return radius.toRRect(rect);
  return RRect.fromRectAndRadius(rect, Radius.circular(TvStyle.cornerFor(size, capsule: capsule)));
}

class _FillPainter extends CustomPainter {
  _FillPainter({required this.color, required this.radius, required this.capsule});

  final Color color;
  final BorderRadius? radius;
  final bool capsule;

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0) return;
    canvas.drawRRect(_shape(size, radius, capsule), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FillPainter old) => old.color != color || old.radius != radius || old.capsule != capsule;
}

/// 块里面的焦点描边：中线离块边缘 [inset] 加半个线宽，整圈落在块里，每个角跟着块自己的圆角。
class _InnerRingPainter extends CustomPainter {
  _InnerRingPainter({required this.color, required this.radius, required this.capsule, required this.inset});

  /// null 表示没有焦点，不画。
  final Color? color;
  final BorderRadius? radius;
  final bool capsule;

  /// 描边外面留出的一道块的底色（深蓝的块用，见 [TvStyle.focusInsetOnSel]）
  final double inset;

  @override
  void paint(Canvas canvas, Size size) {
    final c = color;
    if (c == null) return;
    canvas.drawRRect(
      _shape(size, radius, capsule).deflate(inset + TvStyle.focusRingWidth / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = TvStyle.focusRingWidth
        ..color = c,
    );
  }

  @override
  bool shouldRepaint(_InnerRingPainter old) =>
      old.color != color || old.radius != radius || old.capsule != capsule || old.inset != inset;
}

/// 给自己带焦点、自己画样子的控件（例如复选框的一行）画和别处一样的块和焦点描边：
/// 里面有东西拿到焦点时画描边。自己不拿焦点，不进方向遍历。
class TvFocusWatch extends StatefulWidget {
  const TvFocusWatch({super.key, required this.child, this.capsule = true, this.radius, this.color});

  final Widget child;
  final bool capsule;

  /// 在一组拼块里的圆角（见 `TvTileColumn`）
  final BorderRadius? radius;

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
        radius: widget.radius,
        color: widget.color ?? const Color(0x00000000),
        child: widget.child,
      ),
    );
  }
}

/// 在圆形的东西外面画一圈焦点框（主页的电源键：单独一个圆，不在拼块里）。
/// 离边缘隔开 [TvStyle.focusRingGap]，宽 [TvStyle.focusRingWidth]。
void paintTvFocusRing(Canvas canvas, Size size, Color color) {
  const out = TvStyle.focusRingGap + TvStyle.focusRingWidth / 2;
  canvas.drawCircle(
    size.center(Offset.zero),
    size.shortestSide / 2 + out,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = TvStyle.focusRingWidth
      ..color = color,
  );
}
