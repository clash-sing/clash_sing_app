import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/mac_scrollbars.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// 连上时的深蓝铺到了哪里：从窗口下边往上，过了侧栏顶上再沿着顶条往右。每走一步都通知。
/// 由 `WindowWash` 推着走，画在外框上的东西按它换颜色。
///
/// 前沿只有一个数 [y]（离窗口下边多远，逻辑像素），侧栏和顶条共用：侧栏里一点的「远」是它离窗口下边
/// 多高；顶条里再加上往右的距离乘 [slant]。两边在交界处相等，所以没有接缝。
class FrameFront extends ChangeNotifier {
  FrameFront(this._box);

  /// 连接中停在这里：深蓝盖住开关和状态词那一行，导航还没到。
  static const double wait = 96;
  static const double slant = 0.35;

  /// 前沿那一段渐变多长：刚从下边出来时短，升起来以后长。
  static const double _depthLeast = 56, _depthMost = 170;

  /// 画外框的那一层：量别的东西离窗口下边多远。
  final RenderBox Function() _box;

  /// 窗口多大。
  Size window = Size.zero;

  /// 0 是没有，无穷大是铺满（窗口变大也还是满的）。
  double get y => _y;
  double _y = 0;

  /// 连接开关的中心离窗口右边和下边多远。
  Offset get origin => _origin;
  Offset _origin = Offset.zero;

  double get sidebar => _sidebar;
  double _sidebar = 0;

  static FrameFront? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FrameFrontScope>()?.front;

  void move(double y) {
    _y = y;
    notifyListeners();
  }

  /// 直接到 [y]。可以在建部件的时候叫：这一帧画完再通知。
  void settle(double y) {
    _y = y;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (hasListeners) notifyListeners();
    });
  }

  void place(Offset origin, double sidebar) {
    _origin = origin;
    _sidebar = sidebar;
  }

  /// 走到这里时窗口的右上角也铺满了。
  double get end => window.height + _depthMost + slant * math.max(0, window.width - _sidebar);

  double get depth => _depthLeast + (_depthMost - _depthLeast) * _unit((_y - wait) / 180);

  static double _unit(double v) => v.clamp(0.0, 1.0);

  /// 两头放平：看不出渐变从哪里开始、到哪里结束。
  static double _smooth(double v) {
    final u = _unit(v);
    return u * u * (3 - 2 * u);
  }

  /// [box] 里的一点有多「远」。
  double distance(RenderBox box, Offset at) {
    final p = box.localToGlobal(at, ancestor: _box());
    return window.height - p.dy + slant * math.max(0, p.dx - _sidebar);
  }

  /// 文字和图标换颜色的那一段在底色渐变的正中，比它窄得多：一行字不会整个停在看不清的中间色上。
  (double, double) get _inkBand {
    final half = math.min(16.0, depth / 8), middle = _y - depth / 2;
    return (middle - half, middle + half);
  }

  /// [far] 这么远的地方，字和图标是不是已经换了一半以上。
  bool inked(double far) => far < _y - depth / 2;

  /// 内容面的底色（深色主题）换了几成：过了开关那一行才开始。
  double get pane => _y.isInfinite ? 1 : _unit((_y - wait) / (window.height - wait));

  static const _stops = [0.0, 0.08, 0.17, 0.27, 0.38, 0.5, 0.62, 0.73, 0.83, 0.92, 1.0];

  /// 从 [on] 到 [off] 的一段渐变，两头是「远」等于 [near] 和 [far] 的地方。[foot] 是窗口下边上的一点。
  static Shader rise(Offset foot, double near, double far, Color on, Color off, {double slant = 0}) {
    final from = foot - Offset(0, near);
    return ui.Gradient.linear(
      from,
      from + Offset(slant, -1) * ((far - near) / (1 + slant * slant)),
      [for (final s in _stops) Color.lerp(on, off, _smooth(s))!],
      _stops,
    );
  }

  /// [box] 里的字、图标从 [off] 换到 [on] 的渐变；前沿没有经过它时是 null。[offset] 是它画在哪里。
  Shader? inkShader(RenderBox box, Offset offset, {required Color on, required Color off}) {
    if (_y <= 0 || _y.isInfinite) return null;
    final (near, far) = _inkBand;
    final low = distance(box, Offset(0, box.size.height));
    if (far <= low || near >= low + box.size.height) return null;
    return rise(Offset(offset.dx, offset.dy + box.size.height + low), near, far, on, off);
  }

  /// 画在 [box] 里、和底色一起换的一块（侧栏选中的那一项）：前沿在路上时从 [off] 到 [on] 的渐变，
  /// 停在两头时是 null。
  Shader? groundShader(RenderBox box, {required Color on, required Color off}) {
    if (_y <= 0 || _y.isInfinite) return null;
    return rise(Offset(0, box.size.height + distance(box, Offset(0, box.size.height))), _y - depth, _y, on, off);
  }
}

class FrameFrontScope extends InheritedWidget {
  const FrameFrontScope({super.key, required this.front, required super.child});

  final FrameFront front;

  @override
  bool updateShouldNotify(FrameFrontScope old) => front != old.front;
}

/// 跟着前沿走的一块：前沿过了它的正中，[connected] 就换一次，只在换的那一帧重建。
mixin _OnFront<T extends StatefulWidget> on State<T> {
  FrameFront? _front;
  bool _on = false;

  /// 这一块在前沿的深蓝那一边。外面没有 [FrameFront] 时是 null。
  bool? get connected => _front == null ? null : _on;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final front = isDesktopPlatform ? FrameFront.maybeOf(context) : null;
    if (front == _front) return;
    _front?.removeListener(_moved);
    _front = front?..addListener(_moved);
    if (front == null) return;
    // 还没排版，不知道自己在哪：先按铺满没有算，排完再看一次
    _on = front.y > FrameFront.wait;
    WidgetsBinding.instance.addPostFrameCallback((_) => _moved());
  }

  @override
  void dispose() {
    _front?.removeListener(_moved);
    super.dispose();
  }

  void _moved() {
    final front = _front;
    if (!mounted || front == null) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final on = front.inked(front.distance(box, box.size.center(Offset.zero)));
    if (on != _on) setState(() => _on = on);
  }

  /// 外框此刻的那一组色调。
  DesktopTone toneOf(BuildContext context) => switch (connected) {
    null => DesktopTone.of(context),
    final on => DesktopTone.resolve(Theme.of(context).brightness, connected: on),
  };
}

/// 包住侧栏里的一块：里面的 [AppTone.of] 和 [DesktopTone.of] 取到的是外框此刻的那一组色调，深蓝的前沿
/// 过了这一块的正中就整组换掉。触控的平台原样返回。
///
/// 要跟着前沿一点一点换颜色的字和图标，另外包 [FrameInk]。
class OnWindowFrame extends StatefulWidget {
  const OnWindowFrame({super.key, required this.child});

  final Widget child;

  @override
  State<OnWindowFrame> createState() => _OnWindowFrameState();
}

class _OnWindowFrameState extends State<OnWindowFrame> with _OnFront {
  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) return widget.child;
    final theme = Theme.of(context);
    final tone = toneOf(context);
    return Theme(
      data: theme.copyWith(
        // 导航放不下时的滚动条：默认按主题的明暗取色，浅色主题连上以后是深色压在深蓝上。
        // 停着也画：默认只在滚动时出现，看不出下面还有几项（Mac 上照系统的设置）
        scrollbarTheme: ScrollbarThemeData(
          thumbVisibility: overflowThumbVisibility ?? theme.scrollbarTheme.thumbVisibility,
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
      child: widget.child,
    );
  }
}

/// 外框上只有一种颜色的一样东西（一行字、一个图标）：前沿经过它的那几帧里，下半截已经是连上的颜色，
/// 上半截还是没连上的。别的时候就是平常那样画，没有额外的层。
///
/// [colorOf] 从色调里取它用哪一种颜色；[child] 里的字和图标从 [DefaultTextStyle]、[IconTheme] 拿到它。
/// 没有前沿时（触控的平台）颜色取主题上的。
class FrameInk extends StatefulWidget {
  const FrameInk({super.key, required this.colorOf, required this.child});

  final Color Function(AppTone tone) colorOf;
  final Widget child;

  @override
  State<FrameInk> createState() => _FrameInkState();
}

class _FrameInkState extends State<FrameInk> with _OnFront {
  @override
  Widget build(BuildContext context) {
    final front = _front;
    if (front == null) return _tinted(widget.colorOf(AppTone.of(context)));
    final brightness = Theme.of(context).brightness;
    Color color(bool connected) =>
        widget.colorOf(DesktopTone.resolve(brightness, connected: connected).frame);
    return _InkMask(
      front: front,
      on: color(true),
      off: color(false),
      child: _tinted(color(_on)),
    );
  }

  Widget _tinted(Color color) => DefaultTextStyle.merge(
    style: TextStyle(color: color),
    child: IconTheme.merge(data: IconThemeData(color: color), child: widget.child),
  );
}

class _InkMask extends SingleChildRenderObjectWidget {
  const _InkMask({required this.front, required this.on, required this.off, required super.child});

  final FrameFront front;
  final Color on;
  final Color off;

  @override
  _RenderInkMask createRenderObject(BuildContext context) => _RenderInkMask(front, on, off);

  @override
  void updateRenderObject(BuildContext context, _RenderInkMask renderObject) => renderObject
    ..on = on
    ..off = off;
}

class _RenderInkMask extends RenderProxyBox {
  _RenderInkMask(this._front, this._on, this._off);

  final FrameFront _front;

  Color _on, _off;
  set on(Color value) {
    if (value == _on) return;
    _on = value;
    markNeedsPaint();
  }

  set off(Color value) {
    if (value == _off) return;
    _off = value;
    markNeedsPaint();
  }

  /// 上一次画的时候前沿正经过它。
  bool _crossing = false;

  void _moved() {
    if (!hasSize) return;
    final crossing = _front.inkShader(this, Offset.zero, on: _on, off: _off) != null;
    if (crossing || _crossing) markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _front.addListener(_moved);
  }

  @override
  void detach() {
    _front.removeListener(_moved);
    super.detach();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final shader = _front.inkShader(this, offset, on: _on, off: _off);
    _crossing = shader != null;
    if (shader == null) return super.paint(context, offset);
    final area = offset & size;
    context.canvas.saveLayer(area, Paint());
    super.paint(context, offset);
    context.canvas.drawRect(
      area,
      Paint()
        ..shader = shader
        ..blendMode = BlendMode.srcIn,
    );
    context.canvas.restore();
  }
}
