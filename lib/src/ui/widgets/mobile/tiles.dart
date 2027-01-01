import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

/// 拼块：一组面板合成一个大圆角矩形。
///
/// 规则只有一条：每一块的每个角，贴着整组外轮廓角的用大圆角，其余用小圆角；
/// 块和块之间的缝一样宽。没有例外。
abstract final class Tiles {
  /// 外轮廓的圆角。
  static const double outer = 28;

  /// 组里面的圆角。
  static const double inner = 8;

  /// 块和块之间的缝。
  static const double gap = 4;
}

/// 一组拼块里第 [index] 块（共 [count] 块，排成 [columns] 列，先行后列）该用的圆角。
///
/// [joinTop] / [joinBottom]：这一组的上边 / 下边还紧接着同一组的别的块，
/// 那一边的外角就不算外轮廓，用小圆角。
BorderRadius tileRadius({
  required int index,
  required int count,
  int columns = 1,
  bool joinTop = false,
  bool joinBottom = false,
}) {
  final row = index ~/ columns;
  final col = index % columns;
  final lastRow = (count - 1) ~/ columns;
  // 整组的右边界：不满一行时，以实际有块的最右一列为准
  final rightCol = count < columns ? count - 1 : columns - 1;
  const big = Radius.circular(Tiles.outer);
  const small = Radius.circular(Tiles.inner);
  final top = row == 0 && !joinTop;
  final bottom = row == lastRow && !joinBottom;
  return BorderRadius.only(
    topLeft: top && col == 0 ? big : small,
    topRight: top && col == rightCol ? big : small,
    bottomLeft: bottom && col == 0 ? big : small,
    bottomRight: bottom && col == rightCol ? big : small,
  );
}

/// 按下去缩一点、松手回去的可点区域。能点的东西都用它，读数不用。
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.98,
    this.semanticLabel,
    this.selected,
    this.expanded,
    this.minTouch,
    this.tapHint,
    this.focusRadius = const BorderRadius.all(Radius.circular(Tiles.inner)),
    this.focusColor,
    this.focusHalo,
    this.autofocus = false,
    this.focusNode,
    this.link = false,
    this.hoverDim = true,
    this.customSemanticsActions,
  });

  /// 读屏的自定义操作（右键菜单的那几项，见 contextMenuSemanticsActions）：挂在这一块自己的节点上。
  final Map<CustomSemanticsAction, VoidCallback>? customSemanticsActions;

  /// 这是一处文字链接式的动作（一行字里的「重试」这类）：鼠标操作的平台上用手形光标。
  /// 别的（按钮、列表行、开关）在那里用箭头：手形是给链接的，整屏都是手形是网页的习惯。
  final bool link;

  /// 鼠标停着时整块略微变淡。自己有悬停底色的（列表行）传 false：再变淡一层，行里的小字
  /// 对比度就不够了。
  final bool hoverDim;

  /// 这一屏打开时键盘焦点先落在这里（对话框的默认按钮）。
  final bool autofocus;

  /// 外面要知道焦点在不在这一块、或者要把焦点放过来时给（可以用方向键走的列表）。
  final FocusNode? focusNode;

  /// 键盘聚焦时描边的颜色。不给时：选中的用选中底上的文字色（选中是实心深蓝），其余用深蓝。
  /// 选中但底不是深蓝的块（鼠标操作的平台上的行）要自己给。
  final Color? focusColor;

  /// 键盘聚焦时在 [focusColor] 那一圈外面再画一圈这个颜色（画在这一块外侧，不占位置）。
  /// 实心的块用：里面一圈是底上的字色，底和外面的底色差得远时只靠它看不出焦点。
  final Color? focusHalo;

  /// 点了会怎样，只读给读屏（「点按两次即可……」）。名称说的是内容时，用它说动作。
  final String? tapHint;

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// 会原地展开的：读屏报「已展开 / 已收起」。
  final bool? expanded;

  /// 可点的范围至少这么大（宽和高）。内容比它小时，内容居中、大小不变，
  /// 四周多出来的透明部分也能点。触控目标的下限是 48（鼠标操作的平台是 36）。
  final double? minTouch;

  /// 按下时缩到多大。面板 0.98，电源键 0.94，图标按钮 0.92。
  final double scale;
  final String? semanticLabel;
  final bool? selected;

  /// 键盘聚焦时描边的圆角，和这一块自己的形状一致。
  final BorderRadius focusRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  bool _focused = false;
  bool _hovered = false;

  /// 聚焦时在焦点框外面再画一圈 [Pressable.focusHalo]（画在外侧，不改变大小）。
  Widget _withHalo(Widget child) {
    final halo = widget.focusHalo;
    if (halo == null) return child;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        borderRadius: widget.focusRadius,
        border: _focused ? Border.all(color: halo, width: 2, strokeAlign: BorderSide.strokeAlignOutside) : null,
      ),
      child: child,
    );
  }

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final still = MediaQuery.disableAnimationsOf(context);
    final named = widget.semanticLabel != null;
    // 给了读屏名称时，里面的文字不再重复读一遍。只排除内容：键盘焦点的标志由外面那一层给出，要留着
    final content = ExcludeSemantics(excluding: named, child: widget.child);
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: widget.selected,
      expanded: widget.expanded,
      label: widget.semanticLabel,
      onTap: widget.onTap,
      onTapHint: enabled ? widget.tapHint : null,
      customSemanticsActions: widget.customSemanticsActions,
      // 键盘和鼠标也要能用：Tab 能聚焦（有描边），回车或空格触发，鼠标悬停略微变淡
      child: FocusableActionDetector(
        enabled: enabled,
        autofocus: widget.autofocus,
        focusNode: widget.focusNode,
        // 桌面的读屏按焦点标志跟着键盘走，没有它就不读新的控件。安卓上有名称的块不报：
        // 报了以后键盘焦点一动（对话框打开时的默认按钮），TalkBack 的光标就跟着跳过去
        includeFocusSemantics: !named || isDesktopPlatform,
        mouseCursor: !enabled
            ? MouseCursor.defer
            : isDesktopPlatform && !widget.link
            ? SystemMouseCursors.basic
            : SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onTap?.call(),
          ),
        },
        onShowFocusHighlight: (v) {
          if (mounted && _focused != v) setState(() => _focused = v);
        },
        onShowHoverHighlight: (v) {
          if (mounted && _hovered != v) setState(() => _hovered = v);
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          // 读屏的点按已经由外面的 Semantics 提供。这里再报一次，读屏会把这一块拆成
          // 「没名字的按钮」加「带名字的子节点」两个
          excludeFromSemantics: true,
          onTapDown: enabled ? (_) => _set(true) : null,
          onTapUp: enabled ? (_) => _set(false) : null,
          onTapCancel: enabled ? () => _set(false) : null,
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          child: AnimatedScale(
            scale: _down && !still ? widget.scale : 1,
            duration: Motion.press,
            curve: Curves.easeOut,
            child: _withHalo(DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                // 焦点框跟着这一块自己的形状走（拼块的角、圆形按钮、胶囊）
                borderRadius: widget.focusRadius,
                // 已选中的块本身就是深蓝：焦点框换成它上面的文字色，才看得见
                border: _focused
                    ? Border.all(
                        color:
                            widget.focusColor ??
                            (widget.selected == true ? AppTone.of(context).onSel : AppTone.of(context).sel),
                        width: 2,
                      )
                    : null,
              ),
              child: Opacity(
                opacity: _hovered && !_down && widget.hoverDim ? 0.9 : 1,
                child: widget.minTouch == null
                    ? content
                    : ConstrainedBox(
                        constraints: BoxConstraints(minWidth: widget.minTouch!, minHeight: widget.minTouch!),
                        child: Center(widthFactor: 1, heightFactor: 1, child: content),
                      ),
              ),
            )),
          ),
        ),
      ),
    );
  }
}

/// 里面有东西拿到键盘焦点时，外面画一圈深蓝的框。
///
/// 给自己不画焦点框的控件用（设置页的行是 ListTile，它的焦点只是一层很淡的底色，看不出来）。
/// 只在用键盘的时候画：用鼠标点了以后不留着一圈框。
class FocusOutline extends StatefulWidget {
  const FocusOutline({super.key, required this.radius, required this.child});

  final BorderRadius radius;
  final Widget child;

  @override
  State<FocusOutline> createState() => _FocusOutlineState();
}

class _FocusOutlineState extends State<FocusOutline> {
  bool _has = false;

  @override
  void initState() {
    super.initState();
    // 焦点没动、只是从用鼠标换成用键盘（或反过来）时，框也要跟着出现或撤掉
    FocusManager.instance.addHighlightModeListener(_onMode);
  }

  @override
  void dispose() {
    FocusManager.instance.removeHighlightModeListener(_onMode);
    super.dispose();
  }

  void _onMode(FocusHighlightMode mode) {
    if (mounted && _has) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final show = _has && FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Focus(
      // 只看里面有没有焦点，自己不要焦点
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (v) {
        if (mounted && _has != v) setState(() => _has = v);
      },
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: widget.radius,
          border: show ? Border.all(color: AppTone.of(context).sel, width: 2) : null,
        ),
        child: widget.child,
      ),
    );
  }
}

/// 鼠标在不在上面，交给 [builder] 决定怎么画（触控设备上一直是「不在」）。
class HoverBuilder extends StatefulWidget {
  const HoverBuilder({super.key, required this.builder});

  final Widget Function(BuildContext context, bool hovered) builder;

  @override
  State<HoverBuilder> createState() => _HoverBuilderState();
}

class _HoverBuilderState extends State<HoverBuilder> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: widget.builder(context, _hovered),
  );
}

/// 一块拼块面板。[onTap] 不为空时整块能点。
class Tile extends StatelessWidget {
  const Tile({
    super.key,
    required this.child,
    required this.radius,
    this.onTap,
    this.onLongPress,
    this.color,
    this.padding = const EdgeInsets.fromLTRB(18, 13, 12, 14),
    this.minHeight = 52,
    this.semanticLabel,
    this.selected,
    this.expanded,
    this.adapt = true,
    this.solid = false,
    this.button = false,
    this.customSemanticsActions,
  });

  /// 读屏的自定义操作，交给 [Pressable]。
  final Map<CustomSemanticsAction, VoidCallback>? customSemanticsActions;

  /// 这一块是一颗按钮（不是列表里的一行）：鼠标操作的平台上画成胶囊，不用行的小圆角。
  final bool button;

  /// 这是一颗真正的按钮（确认、取消、删除、粘贴这类动作）：鼠标操作的平台上也画底色。
  /// 不给的话，那里只有选中的和鼠标停着的有底色。
  final bool solid;

  /// 会原地展开的：读屏报「已展开 / 已收起」。
  final bool? expanded;

  /// [minHeight] 和上下内边距是按手指定的：鼠标操作的平台上自动收矮（见 [pointerExtent]）。
  /// 已经按鼠标的尺寸给了数的地方传 false。
  final bool adapt;

  final Widget child;
  final BorderRadius radius;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Color? color;
  final EdgeInsetsGeometry padding;
  final double minHeight;
  final String? semanticLabel;
  final bool? selected;

  @override
  Widget build(BuildContext context) {
    final shrink = adapt && isDesktopPlatform;
    // 触控的平台照旧变淡。鼠标操作的平台上不按鼠标的尺寸收的块（节点行）自己画悬停底色，不变淡
    if (!shrink) {
      return _build(context, fill: color ?? Theme.of(context).colorScheme.surfaceContainerLow, hoverDim: !isDesktopPlatform);
    }
    // 鼠标操作的平台：底色只留给选中的、鼠标停着的、真正的按钮（[solid]）。没有指定颜色、
    // 或指定的就是面板底色的块，平时不画底色；能点的，鼠标移上去才画。指定了别的颜色
    // （深蓝的选中、警告）的照画
    final card = AppTone.of(context).card;
    final flat = !solid && (color == null || color == card);
    final clear = card.withValues(alpha: 0);
    // 画出来的底：面板色换成内容面上分得开的那一种（深色下面板色和内容面几乎同色）
    final paint = color == null || color == card ? DesktopLook.fill(AppTone.of(context)) : color!;
    final tappable = onTap != null || onLongPress != null;
    if (!tappable) return _build(context, fill: flat ? clear : paint, hoverDim: false);
    // 能点的块不管现在是哪种颜色，外面都包同一层：颜色在「选中」和「没选中」之间换时
    // 部件树的形状不变，键盘焦点留在这一块上
    // 平时没有底色的行，鼠标移上去换底色；一直有底色的块（实心的、选中的）底色不变，改成整块变淡
    return HoverBuilder(
      builder: (context, hovered) => _build(context, fill: flat ? (hovered ? paint : clear) : paint, hoverDim: !flat),
    );
  }

  Widget _build(BuildContext context, {required Color fill, required bool hoverDim}) {
    final shrink = adapt && isDesktopPlatform;
    final minHeight = shrink ? pointerExtent(this.minHeight) : this.minHeight;
    // 鼠标操作的平台上一行就是一行，不再连成一片拼块：四个角一样
    final radius = !shrink
        ? this.radius
        : button
        ? PointerDensity.radius
        : PointerDensity.rowRadius;
    // 上下内边距各收 4（不够 4 的收到 0）：一行字的块正好落在收矮以后的高度上
    var padding = this.padding;
    if (shrink) {
      final p = padding.resolve(Directionality.of(context));
      padding = p.copyWith(top: (p.top - 4).clamp(0.0, p.top), bottom: (p.bottom - 4).clamp(0.0, p.bottom));
    }
    // 底色不做隐式动画，给什么画什么。连接 / 断开时整套配色由根部的 AnimatedTheme 渐变，
    // 这里的颜色每一帧都在变；再套一层隐式动画，每一帧都被换目标、从头起步，
    // 会比底部栏和别的块晚三百毫秒才到位。需要「选中」过渡的块自己负责（SelectionReveal）。
    // 圆角（拼块里位置变了）和内边距仍然渐变。鼠标操作的平台上圆角是固定的（传进来的
    // [radius] 不用）。
    final body = TweenAnimationBuilder<BorderRadius?>(
      tween: BorderRadiusTween(end: radius),
      duration: Motion.select,
      curve: Motion.slide,
      builder: (context, r, child) => DecoratedBox(
        decoration: BoxDecoration(color: fill, borderRadius: r),
        child: child,
      ),
      child: AnimatedContainer(
        duration: Motion.select,
        curve: Motion.slide,
        constraints: BoxConstraints(minHeight: minHeight),
        padding: padding,
        child: child,
      ),
    );
    if (onTap == null && onLongPress == null) return body;
    return Pressable(
      onTap: onTap,
      onLongPress: onLongPress,
      semanticLabel: semanticLabel,
      customSemanticsActions: customSemanticsActions,
      selected: selected,
      expanded: expanded,
      focusRadius: radius,
      // 鼠标操作的平台、以及已经按鼠标的尺寸排好的块（选中时底是淡的）：焦点框按这一块实际的
      // 底色选，深蓝底上用浅的，别的底上用深蓝。触控的平台上别的块不指定（按选中与否决定）
      focusColor: adapt && !isDesktopPlatform
          ? null
          : fill == AppTone.of(context).sel
          ? AppTone.of(context).onSel
          : AppTone.of(context).sel,
      // 自己有悬停底色的行不再变淡
      hoverDim: hoverDim,
      child: body,
    );
  }
}

/// 一组竖着排的拼块：自动按位置给每一块算圆角。
class TileColumn extends StatelessWidget {
  const TileColumn({
    super.key,
    required this.children,
    this.joinTop = false,
    this.joinBottom = false,
  });

  /// 每一项是一个「拿到圆角以后造出这一块」的函数。
  final List<Widget Function(BorderRadius radius)> children;
  final bool joinTop;
  final bool joinBottom;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0)
            // 鼠标操作的平台：行没有底色，行与行之间用一条细线分开
            isDesktopPlatform
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: SizedBox(height: 1, child: ColoredBox(color: AppTone.of(context).track)),
                  )
                : const SizedBox(height: Tiles.gap),
          children[i](
            tileRadius(
              index: i,
              count: children.length,
              joinTop: joinTop,
              joinBottom: joinBottom,
            ),
          ),
        ],
      ],
    );
  }
}

/// 给已经自己处理点击的控件（按钮、列表项）加上「按下缩小」：只看手指按下和抬起，
/// 不参与手势竞争，里面的点击照常生效。
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.scale = 0.98});

  final Widget child;
  final double scale;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  Offset? _downAt;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (event) {
        _downAt = event.position;
        _set(true);
      },
      // 手指开始拖了（在滚动列表）：这不是在按它，松开
      onPointerMove: (event) {
        final at = _downAt;
        if (at != null && (event.position - at).distance > kTouchSlop) _set(false);
      },
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down && !still ? widget.scale : 1,
        duration: Motion.press,
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// 「不对」的反馈：[signal] 响一次，[child] 左右抖一下（280ms）。
class Shake extends StatefulWidget {
  const Shake({super.key, required this.signal, required this.child});

  final Listenable signal;
  final Widget child;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  late final Animation<double> _dx = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: -6.0), weight: 25),
    TweenSequenceItem(tween: Tween(begin: -6.0, end: 5.0), weight: 30),
    TweenSequenceItem(tween: Tween(begin: 5.0, end: -3.0), weight: 25),
    TweenSequenceItem(tween: Tween(begin: -3.0, end: 0.0), weight: 20),
  ]).animate(CurvedAnimation(parent: _c, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    widget.signal.addListener(_go);
  }

  @override
  void didUpdateWidget(Shake old) {
    super.didUpdateWidget(old);
    if (old.signal != widget.signal) {
      old.signal.removeListener(_go);
      widget.signal.addListener(_go);
    }
  }

  void _go() {
    if (mounted && !MediaQuery.disableAnimationsOf(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    widget.signal.removeListener(_go);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _dx,
    builder: (context, child) => Transform.translate(offset: Offset(_dx.value, 0), child: child),
    child: widget.child,
  );
}

/// 在原地展开了一块之后调用：展开动画走完时，如果这一块的下半截在屏幕外面，把它滚进来。
///
/// 比屏幕还高的块不动（顶上那一行是人刚点的地方，不能把它滚走）。
///
/// 返回等动画走完的那个定时器：页面可能先关掉的，自己留着取消。
Timer revealAfterExpand(BuildContext context) {
  final still = MediaQuery.disableAnimationsOf(context);
  return Timer(still ? Duration.zero : Motion.open + const Duration(milliseconds: 40), () async {
    // 等这一帧排完版再量：动画的最后一步可能还没落到布局上
    await WidgetsBinding.instance.endOfFrame;
    if (!context.mounted) return;
    final box = context.findRenderObject();
    final viewport = Scrollable.maybeOf(context)?.position.viewportDimension;
    if (box is! RenderBox || viewport == null || box.size.height > viewport) return;
    Scrollable.ensureVisible(
      context,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      duration: still ? Duration.zero : Motion.fade,
      curve: Motion.slide,
    );
  });
}

/// 色块里居中放的一行字含汉字时，挪一点，让汉字的墨迹落在色块正中。
///
/// 居中排的是「行框」，不是字的墨迹。一行里有汉字时，行框由系统的中文字体决定（上半比
/// 下半高得多），汉字的墨迹在行框里偏下；旁边有图标或圆形按钮时更明显。拉丁字母和数字
/// 用的是随包的 Roboto Flex，不偏。
///
/// 挪多少按这一行排版以后的行框算（[liftFor]），不写死比例：各机型的系统中文字体行框
/// 不一样（AOSP 的 Noto Sans CJK 是基线上 1.16、基线下 0.288 个字号），行高、字号不同
/// 时取整的结果也不同。写死一个比例只在量过的那台机器、那一处是对的。
///
/// [child] 是一个 [Text] 时按它的样式量行框；不是的时候量不了，按 [ratio] 上提。
/// 只挪画的位置，占的位置不变。
class CjkLift extends StatelessWidget {
  const CjkLift({super.key, required this.text, required this.fontSize, this.ratio = defaultRatio, required this.child});

  final String text;
  final double fontSize;

  /// [child] 不是 [Text]（量不了行框）时，上提多少个字号。
  final double ratio;
  final Widget child;

  static const double defaultRatio = 0.136;

  /// 另一种情况：汉字和旁边的数字按基线排在一行（读数里的「长期」「天」）。那里要的不是
  /// 在色块里居中，而是让汉字的底边落在数字的基线上：汉字底边比基线低约这么多个字号。
  static const double baselineRatio = 0.09;

  /// 汉字墨迹的中心在基线上方多少个字号。中文字体都按同一个字框（基线下 0.12、基线上
  /// 0.88）设计，行框也一样，差别只在字形大小：从字体文件里量界面上用到的词，
  /// 思源黑体（原生 Android）是 0.37–0.39，三星的 SECCJK 是 0.35–0.37。
  ///
  /// 取 0.35 是在真机上定的，不是两者的平均：屏幕上文字按整像素落位，同一个值在不同的
  /// 色块里会差一两个像素。一台三星手机（一个逻辑像素约 2.8 屏幕像素）上量了 14 处，偏差在
  /// −2.5 到 +1.5 屏幕像素之间，都不到一个逻辑像素；取 0.38 时底部栏和徽标偏低 2 像素。
  /// 原生 Android 模拟器上整体偏高 1 到 2 像素。
  static const double inkCenter = 0.35;

  static bool hasCjk(String s) => s.runes.any((r) => r >= 0x2E80 && r <= 0x9FFF);

  /// 这一行要上提多少（负数是往下放），让汉字的墨迹中心落在行框的中心。
  ///
  /// [baseline] 是基线离行框顶边多远，[lineHeight] 是行框的高，都取排版以后的值
  /// （行高写死、取整都会改变它们，不能用字体里的原始比例算）；
  /// [fontSize] 是放大后的字号。行框的中心在基线上方 `baseline - lineHeight / 2`，
  /// 墨迹的中心在基线上方 `inkCenter * fontSize`：差多少就挪多少。
  static double liftFor({required double baseline, required double lineHeight, required double fontSize}) =>
      baseline - lineHeight / 2 - inkCenter * fontSize;

  // 量一行的行框要排一次版：同样的字、同样的样式只量一次
  static final Map<String, double> _measured = <String, double>{};

  double _lift(BuildContext context) {
    final child = this.child;
    if (child is! Text) return ratio * fontSize;
    final style = DefaultTextStyle.of(context).style.merge(child.style);
    final scaler = child.textScaler ?? MediaQuery.textScalerOf(context);
    final locale = child.locale ?? Localizations.maybeLocaleOf(context);
    final size = style.fontSize ?? fontSize;
    final key =
        '$text|${style.fontFamily}|${style.fontFamilyFallback}|$size|${style.height}|${style.leadingDistribution}|'
        '${style.fontWeight}|${scaler.scale(size)}|$locale';
    final cached = _measured[key];
    if (cached != null) return cached;
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: locale,
      maxLines: 1,
    )..layout();
    // 基线离顶边多远取排版器给布局用的那个值（和画出来的一致）。行框的高取整以后多出来的
    // 不到一个像素加在下面，逐行的度量（computeLineMetrics）却把它算进了基线，差出半个像素
    final lift = liftFor(
      baseline: painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
      lineHeight: painter.height,
      fontSize: scaler.scale(size),
    );
    painter.dispose();
    if (_measured.length > 200) _measured.clear();
    return _measured[key] = lift;
  }

  @override
  Widget build(BuildContext context) =>
      hasCjk(text) ? Transform.translate(offset: Offset(0, -_lift(context)), child: child) : child;
}

/// 写死高度的容器（胶囊、一排标签）跟着系统字号长高：默认字号及以下不变，放大时按比例，
/// 封顶 1.6 倍（和节点行高同一个做法）。不这样的话，字号调到很大时汉字的行高比容器高，
/// 上下被裁。
double scaledExtent(BuildContext context, double base) =>
    base * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);

/// 桌面尺寸表里的一个高度（[PointerDensity]）在现在的字号下是多少。
///
/// 表里的数是默认字号（系统 100%，再乘 [kDesktopTextScale]）下的，默认字号和更小时原样；
/// 字号再调大时按比例长高，封顶和 [scaledExtent] 一样，取整数。
double deskExtent(BuildContext context, double base) =>
    (base * math.max(1.0, scaledExtent(context, 1) / kDesktopTextScale)).roundToDouble();
