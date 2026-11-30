import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';

/// 长列表（节点、订阅）里换选中项：深蓝从旧的一项滑到新的一项，和出站模式那一组
/// （`SlideGrid`）是同一个动作。
///
/// 这些块里有好几行字，颜色各不相同，选中和没选中是反色的。所以深蓝不是盖在上面的一块，
/// 而是「滑到哪里，哪里就是选中的样子」：每一项备着选中、没选中两种样子，深蓝经过的
/// 那一部分露出选中的样子，其余露出没选中的样子。字留在原地，被深蓝扫过时换色，
/// 任何时刻都看得清（经过的中间几项也一样）。
///
/// 用法：把列表包在 [SelectionSlide] 里，每一项用 [SelectionReveal]（带上 `id`）。
/// 新旧两项有一项不在屏幕上（长列表按需加载，量不到位置）时不滑，各自原地铺开。
class SelectionSlide extends StatefulWidget {
  const SelectionSlide({
    super.key,
    required this.selectedId,
    required this.child,
  });

  /// 当前选中的是哪一项（和 [SelectionReveal.id] 对应）。
  final Object? selectedId;
  final Widget child;

  @override
  State<SelectionSlide> createState() => _SelectionSlideState();
}

class _SelectionSlideState extends State<SelectionSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: Motion.select)
        ..addStatusListener((status) {
          if (status != AnimationStatus.completed) return;
          _from = _to = null;
          for (final item in _items.values.toList()) {
            item._slideEnded();
          }
        });
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Motion.slide,
  );
  final Map<Object, _SelectionRevealState> _items = {};

  /// 这一次从哪里滑到哪里（屏幕坐标）。
  Rect? _from, _to;

  /// 选中项刚换、还没决定滑不滑的那一帧。
  bool _deciding = false;

  /// 深蓝此刻在哪里；不在滑动中是 null。
  Rect? get _slab =>
      _from == null || _to == null ? null : Rect.lerp(_from, _to, _t.value);

  @override
  void didUpdateWidget(SelectionSlide old) {
    super.didUpdateWidget(old);
    if (old.selectedId == widget.selectedId) return;
    // 旧位置在这一帧重建之前量；新位置等这一帧排完再量。
    // 上一次还没滑完（连着点了两下）：从深蓝此刻的位置接着走，不跳回出发的那一项
    final from = _slab ?? _items[old.selectedId]?._globalRect();
    _deciding = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _deciding = false;
      final to = _items[widget.selectedId]?._globalRect();
      final slide =
          from != null &&
          to != null &&
          !MediaQuery.disableAnimationsOf(context);
      if (slide) {
        _from = from;
        _to = to;
        _c.forward(from: 0);
      } else {
        // 不滑：上一次没滑完的也到此为止
        _from = _to = null;
        _c.stop();
      }
      for (final item in _items.values.toList()) {
        item._decided(slide ? from.expandToInclude(to) : null);
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _SlideScope(state: this, child: widget.child);
}

class _SlideScope extends InheritedWidget {
  const _SlideScope({required this.state, required super.child});

  final _SelectionSlideState state;

  @override
  bool updateShouldNotify(_SlideScope oldWidget) => false;
}

/// 列表里可以被选中的一项。
///
/// - 在 [SelectionSlide] 里、并且新旧两项都量得到位置：跟着深蓝滑（见 [SelectionSlide]）。
/// - 否则（多选里勾一项、另一项不在屏幕上、不在 [SelectionSlide] 里）：新的样子在原地
///   圆形铺开，盖过旧的样子。点中的那一块从手指落下的地方铺开，没点过就从中心。
///
/// 两种情况都是「裁」出来的：任何时刻每个像素要么是旧样子、要么是新样子，没有半透明的
/// 中间状态（反色的两种样子叠到一半时字是灰的，看不清）。
///
/// [builder] 按给它的 `selected` 画出对应的样子。过渡期间另一种样子多画一份；这要求
/// [builder] 画出来的东西换样子时自己不带颜色渐变（`Tile` 的底色就是直接换的）。
/// 能点、能聚焦、读屏读到的始终是同一份（同一个元素；[builder] 两种样子的部件树形状要一样）：换选中状态时它原地换样子，
/// 键盘焦点和读屏的焦点都留在它上面；多画的那一份只是一张画。
class SelectionReveal extends StatefulWidget {
  const SelectionReveal({
    super.key,
    this.id,
    required this.selected,
    required this.builder,
    this.instantOff,
  });

  /// 原地变成「没选中」时不做铺开，直接换。没选中的样子没有底色（透明）时用：铺开是把
  /// 新样子盖在旧样子上，新样子透明的话旧的深蓝会从下面露出来，两层字叠在一起。
  ///
  /// 不给：鼠标操作的平台上是（那里没选中的块都没有底色），触控的平台上不是。
  final bool? instantOff;

  /// 在 [SelectionSlide] 里用时必须给：和 [SelectionSlide.selectedId] 对应。
  final Object? id;
  final bool selected;
  final Widget Function(BuildContext context, bool selected) builder;

  @override
  State<SelectionReveal> createState() => _SelectionRevealState();
}

class _SelectionRevealState extends State<SelectionReveal>
    with SingleTickerProviderStateMixin {
  /// 原地铺开的进度。
  late final AnimationController _c =
      AnimationController(vsync: this, duration: Motion.select, value: 1)
        ..addStatusListener((status) {
          // 铺满了：撤掉垫在下面的旧样子
          if (status == AnimationStatus.completed && mounted) setState(() {});
        });
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Motion.slide,
  );

  _SelectionSlideState? _scope;
  Object? _registeredId;

  /// 手指最近一次落在这一块里的位置和时刻。
  Offset? _touch;
  DateTime? _touchAt;

  /// 铺开从哪里开始；null 是从中心。
  Offset? _origin;

  /// 选中状态刚换、还在等 [SelectionSlide] 决定滑不滑的那一帧：先停在旧样子上。
  bool _pending = false;

  /// 正跟着深蓝滑（深蓝的路线经过这一项）。这一项的左上角在屏幕上的位置记在 [_topLeft]。
  bool _sliding = false;
  Offset _topLeft = Offset.zero;

  Rect? _globalRect() {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _register(context.getInheritedWidgetOfExactType<_SlideScope>()?.state);
  }

  void _register(_SelectionSlideState? scope) {
    final id = widget.id;
    if (scope == _scope && id == _registeredId) return;
    if (_registeredId != null && _scope?._items[_registeredId] == this) {
      _scope!._items.remove(_registeredId);
    }
    _scope = scope;
    _registeredId = id;
    if (scope != null && id != null) scope._items[id] = this;
  }

  @override
  void didUpdateWidget(SelectionReveal old) {
    super.didUpdateWidget(old);
    _register(_scope);
    if (old.selected == widget.selected) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
      return;
    }
    final at = _touchAt;
    // 刚点过这一块（内核换节点要一点时间）：铺开时从手指的位置开始
    _origin =
        at != null && DateTime.now().difference(at) < const Duration(seconds: 2)
        ? _touch
        : null;
    final scope = _scope;
    // 自己登记过（有 id、没被同名的顶掉）才等：没登记的项收不到决定，会一直停在旧样子上
    if (scope != null &&
        scope._deciding &&
        _registeredId != null &&
        scope._items[_registeredId] == this) {
      // 等这一帧排完，由 SelectionSlide 决定是滑还是各自铺开
      _pending = true;
    } else {
      _reveal();
    }
  }

  void _reveal() {
    if ((widget.instantOff ?? isDesktopPlatform) && !widget.selected) {
      _c.value = 1;
    } else {
      _c.forward(from: 0);
    }
  }

  /// [SelectionSlide] 决定了：[path] 是深蓝这一次经过的范围（屏幕坐标），null 是不滑。
  void _decided(Rect? path) {
    if (!mounted) return;
    final rect = _globalRect();
    final onPath = path != null && rect != null && rect.overlaps(path);
    if (!onPath && !_pending && !_sliding) return;
    setState(() {
      // 上一次在路上、这一次不在了的项，到此不再跟着深蓝
      _sliding = onPath;
      if (onPath) {
        _topLeft = rect.topLeft;
      } else if (_pending) {
        // 不滑：这一项自己换了状态，原地铺开
        _reveal();
      }
      _pending = false;
    });
  }

  void _slideEnded() {
    if (mounted && _sliding) setState(() => _sliding = false);
  }

  @override
  void dispose() {
    if (_registeredId != null && _scope?._items[_registeredId] == this) {
      _scope!._items.remove(_registeredId);
    }
    _c.dispose();
    super.dispose();
  }

  Widget _layer({required bool look, CustomClipper<Path>? clipper}) {
    final live = look == widget.selected;
    final layer = _clipped(look: look, live: live, clipper: clipper);
    // 这一项多高由真的那一份决定。多画的那一份铺满它：两种样子高度不同时（选中的节点多一行
    // 「→ 落到的节点」）矮的那一份撑到一样高，不露出没有底色的缝；高的那一份多出来的裁掉
    if (!live) {
      return Positioned.fill(
        key: const ValueKey('copy'),
        child: ClipRect(
          child: OverflowBox(
            alignment: Alignment.topCenter,
            maxHeight: double.infinity,
            child: layer,
          ),
        ),
      );
    }
    // 能点、能聚焦的那一份的 key 不变：换样子、换上下层都还是同一个元素
    return KeyedSubtree(key: const ValueKey('live'), child: layer);
  }

  Widget _clipped({
    required bool look,
    required bool live,
    CustomClipper<Path>? clipper,
  }) {
    return ClipPath(
      clipper: clipper,
      // 不裁的时候不设裁切：焦点框、按下时的缩放不受影响
      clipBehavior: clipper == null ? Clip.none : Clip.antiAlias,
      child: IgnorePointer(
        ignoring: !live,
        child: ExcludeSemantics(
          excluding: !live,
          child: ExcludeFocus(
            excluding: !live,
            child: widget.builder(context, look),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scope = _scope;
    final List<Widget> layers;
    if (_sliding && scope != null) {
      // 跟着深蓝：没选中的样子铺满，选中的样子只露出深蓝盖着的那一部分
      layers = [
        _layer(look: false),
        _layer(
          look: true,
          clipper: _SlabClip(scope._t, () => scope._slab?.shift(-_topLeft)),
        ),
      ];
    } else if (_pending) {
      // 还没开始动：整块仍是旧样子（新样子已经在了，先不露出来）
      layers = widget.selected
          ? [
              _layer(look: false),
              _layer(look: true, clipper: const _NothingClip()),
            ]
          : [
              _layer(look: false, clipper: const _NothingClip()),
              _layer(look: true),
            ];
    } else if (_c.isAnimating) {
      // 原地铺开：旧样子垫在下面，新样子一圈圈露出来
      layers = [
        _layer(look: !widget.selected),
        _layer(look: widget.selected, clipper: _CircleClip(_t, _origin)),
      ];
    } else {
      layers = [_layer(look: widget.selected)];
    }
    return Listener(
      onPointerDown: (event) {
        _touch = event.localPosition;
        _touchAt = DateTime.now();
      },
      child: Stack(fit: StackFit.passthrough, children: layers),
    );
  }
}

/// 只露出深蓝此刻盖着的那一部分（深蓝的位置换算到这一项自己的坐标里）。
class _SlabClip extends CustomClipper<Path> {
  _SlabClip(Animation<double> t, this.slab) : super(reclip: t);

  final Rect? Function() slab;

  @override
  Path getClip(Size size) {
    final rect = slab();
    // 不在滑动中（刚被打断）：什么都不露
    return rect == null ? Path() : (Path()..addRect(rect));
  }

  @override
  bool shouldReclip(_SlabClip old) => true;
}

class _NothingClip extends CustomClipper<Path> {
  const _NothingClip();

  @override
  Path getClip(Size size) => Path();

  @override
  bool shouldReclip(_NothingClip old) => false;
}

class _CircleClip extends CustomClipper<Path> {
  _CircleClip(this.t, this.origin) : super(reclip: t);

  final Animation<double> t;
  final Offset? origin;

  @override
  Path getClip(Size size) {
    final o = origin ?? size.center(Offset.zero);
    // 铺到最远的那个角为止
    final far = [
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ].map((corner) => (corner - o).distance).reduce(math.max);
    return Path()..addOval(Rect.fromCircle(center: o, radius: far * t.value));
  }

  @override
  bool shouldReclip(_CircleClip old) => old.origin != origin || old.t != t;
}
