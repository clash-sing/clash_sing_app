import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:material_ui/material_ui.dart';

/// 「几个里选一个」的一组等大拼块：选中的那块深蓝自己滑过去，圆角跟着目标位置换。
///
/// 出站模式、规则范围、主页展开的代理组、底部面板里的选项都用它。
///
/// 深蓝滑到哪里，哪里的字就是选中的颜色：滑动期间每一格的内容备着两份，深蓝盖着的
/// 那一部分露出选中的样子，其余是没选中的样子。所以深蓝经过中间的格子时，那一格的字
/// 也看得清（不会是深字压在深蓝上），新选中的一格的字也不用等深蓝到了才出现。
class SlideGrid extends StatefulWidget {
  const SlideGrid({
    super.key,
    required this.count,
    required this.selected,
    required this.itemBuilder,
    required this.onSelect,
    this.columns = 1,
    this.itemHeight = 52,
    this.joinTop = false,
    this.joinBottom = false,
    this.labelOf,
    this.firstRow,
    this.lastRow,
    this.gap = Tiles.gap,
    this.radius,
    this.flat = false,
    this.slabColor,
    this.slabLine,
    this.slabInk,
    this.slabShader,
    this.slabRepaint,
  });

  /// 选中那一块的底、细边、上面的字：不给就是深蓝、没有边、反白。画在窗口外框上时给。
  final Color? slabColor;
  final Color? slabLine;
  final Color? slabInk;

  /// 选中那一块的底（line 是细边）此刻不是一种颜色时用的渐变，坐标是整组自己的；返回 null 就用
  /// [slabColor]、[slabLine]。[slabRepaint] 通知时重画。
  final Shader? Function(RenderBox grid, {required bool line})? slabShader;
  final Listenable? slabRepaint;

  /// 块与块之间的空隙。
  final double gap;

  /// 每一块都用这个圆角；不给就按位置算（一组拼块连成一片，只有外圈是大圆角）。
  final BorderRadius? radius;

  /// 没选中的块平时不画底色，鼠标移上去才画（鼠标操作的平台上的导航和列表）。
  final bool flat;

  /// 只建这几行（含两头）；不传就全部建。放在可滚动区域里、项数可能很多时用：
  /// 外面按滚动位置给出看得见的行。深蓝是按坐标画的，不受影响。
  final int? firstRow;
  final int? lastRow;

  final int count;

  /// 选中的是第几块；没有选中项时传 -1。
  final int selected;
  final int columns;
  final double itemHeight;
  final bool joinTop;
  final bool joinBottom;

  /// 造第 index 块的内容。文字和图标的颜色已经由外层按「选中 / 没选中」设好；
  /// 自己取颜色的话按 `selected` 直接取，不要做渐变（过渡由深蓝的位置决定）。
  final Widget Function(BuildContext context, int index, bool selected) itemBuilder;
  final ValueChanged<int> onSelect;

  /// 读屏名称。
  final String Function(int index)? labelOf;

  @override
  State<SlideGrid> createState() => _SlideGridState();
}

class _SlideGridState extends State<SlideGrid> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.select, value: 1)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) setState(() {});
    });
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Motion.slide);

  /// 这一次从第几块滑过来。
  int _from = -1;

  /// 上一次还没滑完就又换了一块：从深蓝当时的位置接着走，不跳回出发的那一块。
  RRect? _fromShape;

  /// 深蓝最近一次画在哪里。
  RRect? _lastSlab;

  /// 鼠标停在第几块上（只在 [SlideGrid.flat] 时记）。
  int _hover = -1;

  /// 停留的底色还看得见的那几块：鼠标停着的，加上刚离开、还没褪完的。
  final _lit = <int>{};

  bool _valid(int i) => i >= 0 && i < widget.count;

  @override
  void didUpdateWidget(SlideGrid old) {
    super.didUpdateWidget(old);
    if (old.selected == widget.selected) return;
    final slide =
        _valid(old.selected) && _valid(widget.selected) && !MediaQuery.disableAnimationsOf(context);
    if (slide) {
      _fromShape = _c.isAnimating ? _lastSlab : null;
      _from = old.selected;
      _c.forward(from: 0);
    } else {
      _c.value = 1;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// 鼠标操作的平台上所有「几个里选一个」是同一种画法（侧栏、代理组标签、出站模式）：
  /// 没选中的只有字，深蓝在字之间滑动。
  bool get _flat => widget.flat || isDesktopPlatform;

  void _setHover(int i) => setState(() {
    // 系统关了动画：离开的那一块没有褪色的过程，当场撤掉
    if (MediaQuery.disableAnimationsOf(context)) _lit.clear();
    _hover = i;
    if (i >= 0) _lit.add(i);
  });

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final onSlab = widget.slabInk ?? tone.onSel;
    final count = widget.count;
    final columns = widget.columns;
    final itemHeight = widget.itemHeight;
    final selected = widget.selected;
    final gap = widget.gap;
    final rows = count == 0 ? 0 : (count - 1) ~/ columns + 1;
    final height = rows * itemHeight + (rows > 0 ? (rows - 1) * gap : 0);
    final label = Theme.of(context).textTheme.labelLarge!;
    return LayoutBuilder(
      builder: (context, box) {
        final cellW = (box.maxWidth - gap * (columns - 1)) / columns;
        Rect rectOf(int i) => Rect.fromLTWH(
          (i % columns) * (cellW + gap),
          (i ~/ columns) * (itemHeight + gap),
          cellW,
          itemHeight,
        );
        // 鼠标操作的平台上一组格子不再是连成一片的拼块：每一格四个角一样
        BorderRadius radiusOf(int i) => widget.radius ?? (isDesktopPlatform ? PointerDensity.radius : null) ?? tileRadius(
          index: i,
          count: count,
          columns: columns,
          joinTop: widget.joinTop,
          joinBottom: widget.joinBottom,
        );
        final has = _valid(selected);
        // 要建的那几块：不在给定的行里的不建（底色、能点的那一层、选中的样子都不建）
        // 给的行已经在最后一行之后（项数刚变少，外面还没来得及按新的尺寸重算）：退回最后那几行，
        // 不空着
        var firstRow = widget.firstRow ?? 0;
        var lastRow = widget.lastRow;
        if (lastRow != null && rows > 0 && firstRow > rows - 1) {
          final span = lastRow - firstRow;
          lastRow = rows - 1;
          firstRow = math.max(0, lastRow - span);
        }
        final first = (firstRow * columns).clamp(0, count);
        final end = lastRow == null ? count : ((lastRow + 1) * columns).clamp(first, count);
        final sliding = has && _c.isAnimating && _valid(_from);
        // 深蓝此刻的位置和圆角
        final begin = sliding ? (_fromShape ?? radiusOf(_from).toRRect(rectOf(_from))) : null;
        RRect slab() => _lastSlab = begin == null
            ? radiusOf(selected).toRRect(rectOf(selected))
            : RRect.lerp(begin, radiusOf(selected).toRRect(rectOf(selected)), _t.value)!;

        Widget content(int i, bool on) => DefaultTextStyle(
          style: label.copyWith(color: on ? onSlab : tone.ink),
          child: IconTheme.merge(
            data: IconThemeData(color: on ? onSlab : tone.mut, size: 22),
            child: widget.itemBuilder(context, i, on),
          ),
        );
        // 深蓝这一次经过的范围：只有它碰得到的格子需要备选中的样子
        final path = begin == null ? Rect.zero : begin.outerRect.expandToInclude(rectOf(selected));
        // 自己一个重画范围：深蓝滑动的每一帧只重画这一组，不带着同一页的其它内容
        // （主页上是整页文字，外面还有一层整页的遮罩）
        return RepaintBoundary(
          child: SizedBox(
          // 宽高都定死：里面的深蓝每一帧换位置只在这一组里重新排版，不往外传
          // （往外传的话，外面的一列跟着重排、重画，重画范围就白设了）
          width: box.maxWidth,
          height: height,
          child: Stack(
            children: [
              for (var i = first; i < end; i++)
                if (!_flat)
                  Positioned.fromRect(
                    key: ValueKey('slide-grid-card-$i'),
                    rect: rectOf(i),
                    child: DecoratedBox(
                      decoration: BoxDecoration(color: tone.card, borderRadius: radiusOf(i)),
                    ),
                  )
                // 平的一组：只有鼠标停着的（和刚离开的）那一块画底色
                else if (_lit.contains(i))
                  Positioned.fromRect(
                    key: ValueKey('slide-grid-card-$i'),
                    rect: rectOf(i),
                    child: _HoverFill(
                      on: i == _hover,
                      // 用内容面上分得开的那一种
                      color: DesktopLook.fill(tone),
                      borderRadius: radiusOf(i),
                      onGone: () => setState(() => _lit.remove(i)),
                    ),
                  ),
              // 深蓝是画出来的，跟着动画重画，不重建也不重新排版。这一组在 LayoutBuilder 里面：
              // 里面只要有东西逐帧重建，LayoutBuilder 就要重新排版，一路传到外面的一列，
              // 外面跟着重画——下面设的重画范围就白设了
              if (has)
                Positioned.fill(
                  // 夹在两段带 key 的子项中间：自己也带 key，换了要建的行时它还是原来那一个
                  key: const ValueKey('slide-grid-slab-layer'),
                  child: CustomPaint(
                    key: const ValueKey('slide-grid-slab'),
                    painter: SlideSlabPainter(
                      _t,
                      slab,
                      widget.slabColor ?? tone.sel,
                      line: widget.slabLine,
                      repaint: widget.slabRepaint,
                      shader: switch (widget.slabShader) {
                        null => null,
                        final of => ({required line}) => of(this.context.findRenderObject()! as RenderBox, line: line),
                      },
                    ),
                  ),
                ),
              // 能点的那一层。滑动期间全部是没选中的样子（选中的样子在上面那一层里）
              for (var i = first; i < end; i++)
                Positioned.fromRect(
                  // 按序号挂着：滚动时换了要建的行，留下来的块还是原来那一个（焦点、按下的状态不丢）
                  key: ValueKey('slide-grid-item-$i'),
                  rect: rectOf(i),
                  child: Pressable(
                    focusRadius: radiusOf(i),
                    // 选中的底不是深蓝（画在窗口外框上）时，焦点框用选中块上的字色：反白在浅底上看不见
                    focusColor: i == selected ? widget.slabInk : null,
                    onTap: () => widget.onSelect(i),
                    selected: i == selected,
                    semanticLabel: widget.labelOf?.call(i),
                    child: content(i, i == selected && !sliding),
                  ),
                ),
              // 看鼠标停在哪一块的那一层：块与块之间的空隙一边一半也算进去，移过去的时候底色不断。
              // 盖在最上面、什么都不挡：点、按、右键都落到下面那一层
              if (_flat)
                for (var i = first; i < end; i++)
                  Positioned.fromRect(
                    key: ValueKey('slide-grid-hover-$i'),
                    rect: rectOf(i).inflate(gap / 2).intersect(Offset.zero & Size(box.maxWidth, height)),
                    child: MouseRegion(
                      opaque: false,
                      hitTestBehavior: HitTestBehavior.translucent,
                      onEnter: (_) => _setHover(i),
                      onExit: (_) {
                        if (_hover == i) _setHover(-1);
                      },
                    ),
                  ),
              // 滑动期间：深蓝盖着的那一部分露出选中的样子。只是一层画，不接点击、不进读屏
              if (sliding)
                Positioned.fill(
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: ExcludeFocus(
                        child: ClipPath(
                          clipper: _RRectClip(_t, slab),
                          child: Stack(
                            children: [
                              for (var i = first; i < end; i++)
                                if (rectOf(i).overlaps(path))
                                  Positioned.fromRect(rect: rectOf(i), child: content(i, true)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        );
      },
    );
  }
}

/// 鼠标停着的底色：移上来渐渐出现，移开渐渐褪掉，褪完叫 [onGone]。
///
/// 只有透明度在动，不重建也不重新排版（[SlideGrid] 在 LayoutBuilder 里面，理由见那里）。
class _HoverFill extends StatefulWidget {
  const _HoverFill({required this.on, required this.color, required this.borderRadius, required this.onGone});

  final bool on;
  final Color color;
  final BorderRadius borderRadius;
  final VoidCallback onGone;

  @override
  State<_HoverFill> createState() => _HoverFillState();
}

class _HoverFillState extends State<_HoverFill> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.hover)
    ..addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) widget.onGone();
    });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c.duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.hover;
    if (widget.on && _c.isDismissed) _c.forward();
  }

  @override
  void didUpdateWidget(_HoverFill old) {
    super.didUpdateWidget(old);
    if (old.on != widget.on) widget.on ? _c.forward() : _c.reverse();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _c,
    child: DecoratedBox(
      decoration: BoxDecoration(color: widget.color, borderRadius: widget.borderRadius),
    ),
  );
}

/// 画 [SlideGrid] 的深蓝块：位置和圆角每一帧现算。
class SlideSlabPainter extends CustomPainter {
  SlideSlabPainter(Animation<double> t, this.shape, this.color, {this.line, this.shader, Listenable? repaint})
    : super(repaint: Listenable.merge([t, repaint]));

  /// 深蓝此刻的位置和圆角（这一组自己的坐标）。
  final RRect Function() shape;
  final Color color;

  /// 里面一圈 1 像素的细边；没有就不画。
  final Color? line;

  /// 见 [SlideGrid.slabShader]。
  final Shader? Function({required bool line})? shader;

  @override
  void paint(Canvas canvas, Size size) {
    final slab = shape();
    final fill = shader?.call(line: false);
    // 有着色时颜色只留不透明的：画的时候它的透明度会再乘到着色上，半透明的块就更淡了
    canvas.drawRRect(slab, Paint()
      ..color = fill == null ? color : const Color(0xFF000000)
      ..shader = fill);
    if (line case final line?) {
      final edge = shader?.call(line: true);
      canvas.drawRRect(
        slab.deflate(0.5),
        Paint()
          ..color = edge == null ? line : const Color(0xFF000000)
          ..shader = edge
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(SlideSlabPainter old) => true;
}

class _RRectClip extends CustomClipper<Path> {
  _RRectClip(Animation<double> t, this.shape) : super(reclip: t);

  final RRect Function() shape;

  @override
  Path getClip(Size size) => Path()..addRRect(shape());

  @override
  bool shouldReclip(_RRectClip old) => true;
}

/// 横着排的一条选择器：每一项宽度由内容决定（底部导航、节点页顶上的代理组标签）。
///
/// 换选中项时，先量出换完以后每一项在哪里，再让深蓝的胶囊和所有的项
/// 用同一段时间、同一条曲线一起走过去。
class SlideStrip extends StatefulWidget {
  const SlideStrip({
    super.key,
    required this.count,
    required this.selected,
    required this.itemBuilder,
    required this.onSelect,
    this.spaceBetween = false,
    this.gap = 0,
    this.labelOf,
    this.shrinkSelected = false,
    this.minTouchHeight = 48,
  });

  /// 每一项可点的高度至少这么多。选中的胶囊只包住内容，不跟着变高。
  final double minTouchHeight;

  final int count;
  final int selected;
  final Widget Function(BuildContext context, int index, bool selected)
  itemBuilder;
  final ValueChanged<int> onSelect;

  /// 放不下时让选中的那一项收窄（它里面的文字自己截断），其余各项不动。
  final bool shrinkSelected;

  /// 是否把各项均匀摊开占满宽度（底部导航）。否则紧挨着排（标签）。
  final bool spaceBetween;
  final double gap;
  final String Function(int index)? labelOf;

  @override
  State<SlideStrip> createState() => _SlideStripState();
}

class _SlideStripState extends State<SlideStrip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Motion.select,
  )..value = 1;
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Motion.slide,
  );
  final _stack = GlobalKey();
  List<GlobalKey> _keys = [];

  /// 每一项内容的 key：只用来取内容的高度（胶囊只包住内容）。
  List<GlobalKey> _inner = [];
  List<double> _lefts = [];

  /// 每一项的宽度（和 [_lefts] 一起，用来判断空隙里的一点离哪一项近）。
  List<double> _widths = [];
  List<double> _from = [];
  Rect? _rect;
  Rect? _rectFrom;

  @override
  void initState() {
    super.initState();
    _keys = List.generate(widget.count, (_) => GlobalKey());
    _inner = List.generate(widget.count, (_) => GlobalKey());
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _measure(animate: false),
    );
  }

  @override
  void didUpdateWidget(SlideStrip old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count) {
      _keys = List.generate(widget.count, (_) => GlobalKey());
      _inner = List.generate(widget.count, (_) => GlobalKey());
      _lefts = [];
    }
    final animate =
        old.selected != widget.selected && old.count == widget.count;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _measure(animate: animate),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// 当前这一帧里，每一项实际画在哪里（含正在进行的位移）。
  List<double> _shownLefts() => [
    for (var i = 0; i < _lefts.length; i++)
      _lefts[i] +
          (i < _from.length ? (_from[i] - _lefts[i]) * (1 - _t.value) : 0),
  ];

  void _measure({required bool animate}) {
    if (!mounted) return;
    final stack = _stack.currentContext?.findRenderObject() as RenderBox?;
    if (stack == null || !stack.hasSize) return;
    final shownLefts = _shownLefts();
    final shownRect = _rect == null || _rectFrom == null
        ? _rect
        : Rect.lerp(_rectFrom, _rect, _t.value);
    final lefts = <double>[];
    final widths = <double>[];
    Rect? rect;
    for (var i = 0; i < _keys.length; i++) {
      final box = _keys[i].currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      // 量到的位置带着这一帧还没走完的位移，减掉才是布局里的真实位置
      final drift = i < _from.length && i < _lefts.length
          ? (_from[i] - _lefts[i]) * (1 - _t.value)
          : 0.0;
      final o = box
          .localToGlobal(Offset.zero, ancestor: stack)
          .translate(-drift, 0);
      lefts.add(o.dx);
      widths.add(box.size.width);
      if (i == widget.selected) {
        // 位置和宽度量外层（它不随按下缩小）；高度取内容的，在可点范围里居中
        final inner =
            _inner[i].currentContext?.findRenderObject() as RenderBox?;
        final h = inner != null && inner.hasSize
            ? inner.size.height
            : box.size.height;
        rect = Rect.fromLTWH(
          o.dx,
          o.dy + (box.size.height - h) / 2,
          box.size.width,
          h,
        );
      }
    }
    final still = MediaQuery.disableAnimationsOf(context);
    // 滑到一半时因为别的原因重建：只更新终点，从眼下的位置接着滑完，不掐断
    final carryOn =
        !animate && _c.isAnimating && shownLefts.length == lefts.length;
    final move = (animate || carryOn) && !still;
    setState(() {
      _from = move && shownLefts.length == lefts.length ? shownLefts : lefts;
      _rectFrom = move ? shownRect : rect;
      _lefts = lefts;
      _widths = widths;
      _rect = rect;
    });
    if (animate && !still) {
      _c.forward(from: 0);
    } else if (carryOn && !still) {
      _c.forward(from: 0);
    } else {
      _c.value = 1;
    }
  }

  /// 横坐标 [x] 离哪一项最近（按到那一项左右边缘的距离）。还没量过时返回 null。
  int? _nearest(double x) {
    if (_lefts.length != widget.count || _widths.length != widget.count) return null;
    int? best;
    var bestDistance = double.infinity;
    for (var i = 0; i < _lefts.length; i++) {
      final left = _lefts[i], right = _lefts[i] + _widths[i];
      final distance = x < left ? left - x : (x > right ? x - right : 0.0);
      if (distance < bestDistance) {
        bestDistance = distance;
        best = i;
      }
    }
    return best;
  }

  Widget _maybeFlexible(int i, Widget child) =>
      widget.shrinkSelected && i == widget.selected
      ? Flexible(child: child)
      : child;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    // 宽度或字号变了，各项会重新排：下一帧重新量一次
    final layoutKey = (
      MediaQuery.sizeOf(context).width,
      MediaQuery.textScalerOf(context),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final key = (layoutKey, constraints.maxWidth);
        if (_layoutKey != key) {
          final first = _layoutKey == null;
          _layoutKey = key;
          if (!first) {
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _measure(animate: false),
            );
          }
        }
        return _buildStrip(context, tone);
      },
    );
  }

  Object? _layoutKey;

  Widget _buildStrip(BuildContext context, AppTone tone) {
    return AnimatedBuilder(
      animation: _t,
      builder: (context, _) {
        final rect = _rect == null
            ? null
            : Rect.lerp(_rectFrom ?? _rect, _rect, _t.value);
        return Stack(
          key: _stack,
          children: [
            // 摊开排时各项之间有空隙。空隙也能点：算点中离得近的那一项。
            // 它在各项的下面，点在项上时轮不到它
            if (widget.spaceBetween)
              Positioned.fill(
                child: ExcludeSemantics(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (d) {
                      final i = _nearest(d.localPosition.dx);
                      if (i != null) widget.onSelect(i);
                    },
                  ),
                ),
              ),
            if (rect != null)
              Positioned.fromRect(
                rect: rect,
                child: DecoratedBox(
                  key: const ValueKey('slide-capsule'),
                  decoration: ShapeDecoration(
                    color: tone.sel,
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            Row(
              mainAxisAlignment: widget.spaceBetween
                  ? MainAxisAlignment.spaceBetween
                  : MainAxisAlignment.start,
              children: [
                for (var i = 0; i < widget.count; i++) ...[
                  if (i > 0 && widget.gap > 0) SizedBox(width: widget.gap),
                  _maybeFlexible(
                    i,
                    Transform.translate(
                      offset: Offset(
                        i < _from.length && i < _lefts.length
                            ? (_from[i] - _lefts[i]) * (1 - _t.value)
                            : 0,
                        0,
                      ),
                      child: KeyedSubtree(
                        key: _keys[i],
                        child: Pressable(
                          focusRadius: const BorderRadius.all(
                            Radius.circular(999),
                          ),
                          scale: 0.96,
                          onTap: () => widget.onSelect(i),
                          selected: i == widget.selected,
                          semanticLabel: widget.labelOf?.call(i),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: widget.minTouchHeight,
                            ),
                            child: Center(
                              widthFactor: 1,
                              heightFactor: 1,
                              // 胶囊的高度取内容的高度
                              child: DecoratedBox(
                                key: _inner[i],
                                // 第一帧还没量过位置，滑动的那一块画不出来：选中的这一项先自己带底
                                decoration: ShapeDecoration(
                                  color: rect == null && i == widget.selected ? tone.sel : null,
                                  shape: const StadiumBorder(),
                                ),
                                child: AnimatedDefaultTextStyle(
                                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
                                  style: Theme.of(context).textTheme.labelLarge!
                                      .copyWith(
                                        color: i == widget.selected
                                            ? tone.onSel
                                            : tone.ink,
                                      ),
                                  child: _SelectedIconTheme(
                                    selected: i == widget.selected,
                                    size: 22,
                                    child: widget.itemBuilder(
                                      context,
                                      i,
                                      i == widget.selected,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}

/// 一项里的图标颜色：换选中状态时渐变过去，和文字同一拍。
///
/// 深蓝滑过去要一小会儿：图标一下子换成选中的颜色的话，深蓝还没到，是浅色图标压在浅底上。
/// 渐变的是「选中的程度」，两头的颜色每一帧都取当时的主题，所以连接 / 断开时整套配色
/// 在变也不会落在后面。
class _SelectedIconTheme extends StatelessWidget {
  const _SelectedIconTheme({required this.selected, required this.child, this.size});

  final bool selected;
  final double? size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: selected ? 1 : 0),
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
      builder: (context, t, child) => IconTheme.merge(
        data: IconThemeData(color: Color.lerp(tone.mut, tone.onSel, t), size: size),
        child: child!,
      ),
      child: child,
    );
  }
}

/// 放不下时整行最多缩到这个比例。再小就看不清了，而且等于把系统字号放大抵消掉
/// （把字号调到 2 倍的人，看到的字只大了一成多）。到这个比例还放不下就换排法。
const double kMinFitScale = 0.85;

double _textWidth(BuildContext context, String text, TextStyle? style, {double maxScale = double.infinity}) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: maxScale),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// 一行字按此处的字体、系统字号（最多放大到 [maxScale] 倍）排出来有多宽。
double textLineWidth(BuildContext context, String text, TextStyle? style, {double maxScale = double.infinity}) =>
    _textWidth(context, text, style, maxScale: maxScale);

/// 鼠标操作的平台上 [SlideStrip] 的一格：高 [PointerDensity.segment]，字左右各空 14。
class SegmentCell extends StatelessWidget {
  const SegmentCell({super.key, required this.child});

  static const double pad = 14;

  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: deskExtent(context, PointerDensity.segment),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: pad),
      child: Center(widthFactor: 1, child: child),
    ),
  );
}

/// 几个词放进一排等宽的格子（[SlideGrid]，格子之间隔 [gap]），字不缩、每个词左右各空 [pad] 时这一排
/// 多宽。字用格子里的那一档（labelLarge），[style] 是另外改的。
double labelsWidth(BuildContext context, List<String> texts, {double gap = Tiles.gap, TextStyle? style, required double pad}) {
  if (texts.isEmpty) return 0;
  style = Theme.of(context).textTheme.labelLarge?.merge(style);
  var widest = 0.0;
  for (final t in texts) {
    widest = math.max(widest, _textWidth(context, t, style));
  }
  // 多留一个像素：量出来正好等于时，排版的取整不至于把它挤成两行
  return texts.length * (widest + pad * 2 + 1) + gap * (texts.length - 1);
}

/// 一行放不下的标题怎么排：先整行缩小（不低于 [kMinFitScale]）；还放不下，[twoLines] 时折成
/// 两行，否则按缩小后的字号截断。放得下时原样返回（`style` 不变、一行）。
///
/// 页面标题、主页的应用名用它：字多的语言加上系统字号调大时，不再一上来就省略。
(TextStyle, int) fitLineStyle(
  BuildContext context,
  String text,
  TextStyle style,
  double maxWidth, {
  bool twoLines = false,
}) {
  if (!maxWidth.isFinite || maxWidth <= 0) return (style, 1);
  final natural = _textWidth(context, text, style);
  // 留半个像素：量出来正好等于可用宽度时，排版的取整不至于把最后一个字挤掉
  if (natural <= maxWidth - 0.5) return (style, 1);
  final size = style.fontSize ?? 14;
  var scale = (maxWidth - 0.5) / natural;
  // 字距不随字号缩，按宽度的比例缩一次还会宽出一点：缩完再量，不够再按量到的比例缩
  for (var i = 0; i < 3 && scale >= kMinFitScale; i++) {
    final width = _textWidth(context, text, style.copyWith(fontSize: size * scale));
    if (width <= maxWidth - 0.5) return (style.copyWith(fontSize: size * scale), 1);
    scale *= (maxWidth - 0.5) / width;
  }
  if (scale >= kMinFitScale) return (style.copyWith(fontSize: size * scale), 1);
  return (style.copyWith(fontSize: size * kMinFitScale), twoLines ? 2 : 1);
}

/// 几选一的格子里居中的一行字。
///
/// 格子是等宽的，字多的语言（英文「Follow global」）或者系统字号调大时一行放不下。
/// - 放得下：和直接写 `Center(child: Text(...))` 一模一样。
/// - 差一点：整行按比例缩小到正好放下（不低于 [kMinFitScale]），不裁字、不省略
///   （省略掉的正是区分各选项的那几个字母）。
/// - 差得多：按 [kMinFitScale] 的字号折成两行。
class FitLabel extends StatelessWidget {
  const FitLabel(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final natural = _textWidth(context, text, style);
      final fits = !box.hasBoundedWidth || natural <= 0 || box.maxWidth / natural >= kMinFitScale;
      if (fits) {
        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            // 汉字的墨迹挪到格子正中（见 CjkLift）
            child: CjkLift(
              text: text,
              fontSize: style?.fontSize ?? DefaultTextStyle.of(context).style.fontSize ?? 14,
              child: Text(text, maxLines: 1, softWrap: false, style: style),
            ),
          ),
        );
      }
      // 两行：按下限的字号排版，撑满格子的宽；格子太矮时再整体缩一点，不出格
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: box.maxWidth / kMinFitScale,
            child: Text(text, maxLines: 2, textAlign: TextAlign.center, style: style),
          ),
        ),
      );
    },
  );
}

/// 一块里的「图标 + 一行字」（添加订阅页的选择文件、扫描二维码、粘贴）。
///
/// 几块并排时每块很窄：放不下先整行缩小（不低于 [kMinFitScale]）；还放不下就改成图标在上、
/// 字在下（和主页的测速块同一种排法），字最多两行。
class FitIconLabel extends StatelessWidget {
  const FitIconLabel({super.key, this.icon, required this.label, required this.color});

  final IconData? icon;
  final String label;
  final Color color;

  static const _row = TextStyle(fontSize: 13, fontWeight: FontWeight.w700);
  static const _stacked = TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w700);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final natural = _textWidth(context, label, _row) + (icon == null ? 0 : 26);
      final fits = !box.hasBoundedWidth || box.maxWidth / natural >= kMinFitScale;
      if (fits || icon == null) {
        // 没有图标的（粘贴）没有别的排法可换：折两行
        if (!fits) return FitLabel(label, style: _row.copyWith(color: color));
        return Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 20, color: color),
                  const SizedBox(width: 6),
                ],
                CjkLift(
                  text: label,
                  fontSize: 13,
                  child: Text(label, maxLines: 1, softWrap: false, style: _row.copyWith(color: color)),
                ),
              ],
            ),
          ),
        );
      }
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: SizedBox(
            width: box.maxWidth,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(height: 2),
                Text(label, maxLines: 2, textAlign: TextAlign.center, style: _stacked.copyWith(color: color)),
              ],
            ),
          ),
        ),
      );
    },
  );
}
