import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 横着滚的一排（节点页的代理组标签）：还能往哪一头滚，哪一头就渐隐。
///
/// 不渐隐的话，最边上的一项被一刀切掉一半，看不出后面还有。和主页展开的代理组上下渐隐
/// 是同一种做法。只在「能不能滚」变了的时候重建，滚动途中不动。
///
/// 桌面上没有手指：这一排可以按住鼠标拖，鼠标停在上面滚滚轮时横着走（框架默认两样都不行：
/// 鼠标拖不动可滚动组件，竖着的滚轮只滚竖着的列表）。
class EdgeFade extends StatefulWidget {
  const EdgeFade({super.key, required this.child, this.extent = 24});

  /// 里面要有一个横向的可滚动组件。
  final Widget child;

  /// 渐隐的那一段有多宽。
  final double extent;

  @override
  State<EdgeFade> createState() => EdgeFadeState();
}

@visibleForTesting
class EdgeFadeState extends State<EdgeFade> {
  /// 开头那一头（从左往右排时是左边）还能滚。
  bool fadeStart = false;

  /// 结尾那一头还能滚。
  bool fadeEnd = false;

  final _childKey = GlobalKey();

  /// 里面那个横向可滚动组件的位置，滚轮要用。
  ScrollPosition? _position;

  /// 竖着的滚轮落在这一排上：这一排还能滚就横着走，并把这一下占住，外面的页面不跟着滚。
  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final position = _position;
    if (position == null || !position.hasPixels || !position.hasContentDimensions) return;
    final delta = event.scrollDelta;
    // 只管纯竖向的滚轮。带横向分量的（触控板）和按着 Shift 的，框架自己会按横向处理：
    // 这里再转一次，到头的时候会往反方向走，还会把外面页面该得的那一下占掉
    if (delta.dy == 0 || delta.dx != 0) return;
    final modifiers = ScrollConfiguration.of(context).pointerAxisModifiers;
    if (HardwareKeyboard.instance.logicalKeysPressed.any(modifiers.contains)) return;
    if (_targetOf(event, position) == position.pixels) return;
    // 每次登记的要是同一个方法：Windows 上一格分成很多小步，SmoothWheel 按回调认这一次滑动归谁，
    // 每一步给一个新的闭包的话只有第一步走得成
    GestureBinding.instance.pointerSignalResolver.register(event, _scrollBy);
  }

  /// 这一下滚完停在哪里：不过头。
  double _targetOf(PointerScrollEvent event, ScrollPosition position) =>
      (position.pixels + event.scrollDelta.dy).clamp(position.minScrollExtent, position.maxScrollExtent);

  void _scrollBy(PointerSignalEvent event) {
    final position = _position!;
    position.jumpTo(_targetOf(event as PointerScrollEvent, position));
  }

  void _track(BuildContext? context, ScrollMetrics metrics) {
    if (metrics.axis != Axis.horizontal) return;
    if (context != null) _position = Scrollable.maybeOf(context)?.position ?? _position;
    _update(metrics);
  }

  void _update(ScrollMetrics metrics) {
    if (metrics.axis != Axis.horizontal) return;
    final start = metrics.pixels > metrics.minScrollExtent + 2;
    final end = metrics.pixels < metrics.maxScrollExtent - 2;
    if (start == fadeStart && end == fadeEnd) return;
    // 可能正在排版：等这一帧结束再重建
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (start != fadeStart || end != fadeEnd)) {
        setState(() {
          fadeStart = start;
          fadeEnd = end;
        });
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    // 加上、去掉遮罩时里面的可滚动组件要是同一个（带着它的滚动位置），所以用 GlobalKey 挂着
    final listened = NotificationListener<ScrollMetricsNotification>(
      key: _childKey,
      onNotification: (n) {
        _track(n.context, n.metrics);
        return false;
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          _track(n.context, n.metrics);
          return false;
        },
        child: Listener(
          onPointerSignal: _onSignal,
          child: ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: const {...PointerDeviceKind.values},
            ),
            child: widget.child,
          ),
        ),
      ),
    );
    if (!fadeStart && !fadeEnd) return listened;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final left = rtl ? fadeEnd : fadeStart, right = rtl ? fadeStart : fadeEnd;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) {
        final edge = (widget.extent / rect.width).clamp(0.0, 0.5);
        return LinearGradient(
          colors: [
            left ? Colors.transparent : Colors.black,
            Colors.black,
            Colors.black,
            right ? Colors.transparent : Colors.black,
          ],
          stops: [0, edge, 1 - edge, 1],
        ).createShader(rect);
      },
      child: listened,
    );
  }
}
