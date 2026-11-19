import 'package:material_ui/material_ui.dart';

/// 横着滚的一排（节点页的代理组标签、规则页的规则类型）：还能往哪一头滚，哪一头就渐隐。
///
/// 不渐隐的话，最边上的一项被一刀切掉一半，看不出后面还有。和主页展开的代理组上下渐隐
/// 是同一种做法。只在「能不能滚」变了的时候重建，滚动途中不动。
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
        _update(n.metrics);
        return false;
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          _update(n.metrics);
          return false;
        },
        child: widget.child,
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
