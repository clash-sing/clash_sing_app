import 'package:material_ui/material_ui.dart';

/// 标出滚动列表里第一个（[first]）和最后一个（[last]）能拿焦点的项：里面拿到焦点时，
/// 列表滚到顶、滚到底。
///
/// 方向键把焦点交给一项时，框架只滚到这一项的边刚好露出来。列表两头的留白
/// （电视的安全区、拿到焦点放大的那一点）和第一项上面的组名还在屏幕外：描边会贴着边或者被切掉，
/// 而再往外没有别的项了，按方向键滚不出来。所以在这里补上。
///
/// 本身不能拿焦点，也不进方向遍历。哪一项在两头会变时，始终包着它、只改 [first] 和 [last]：
/// 包与不包会改变部件树的形状，里面拿着焦点的那一项会被重建，焦点就丢了。
class TvListEdge extends StatefulWidget {
  const TvListEdge({super.key, this.first = false, this.last = false, required this.child});

  /// 这一项现在是不是第一项。只有一项时滚到顶。
  final bool first;

  /// 这一项现在是不是最后一项
  final bool last;

  final Widget child;

  @override
  State<TvListEdge> createState() => _TvListEdgeState();
}

class _TvListEdgeState extends State<TvListEdge> {
  bool _focused = false;

  /// 上一次滚到的那一头在哪里；没有滚过时是 null
  double? _edge;

  void _reveal() {
    if (!mounted || !_focused || !(widget.first || widget.last)) return;
    final position = Scrollable.maybeOf(context)?.position;
    if (position == null || !position.hasContentDimensions) return;
    final edge = widget.first ? position.minScrollExtent : position.maxScrollExtent;
    if (position.pixels == edge) {
      // 已经在那一头：内容变矮时列表自己会收到新的底，也走到这里
      _edge = edge;
      return;
    }
    // 上一次滚到那一头以后列表又被滚开了：重建时留在现在的位置
    if (_edge != null && position.pixels != _edge) return;
    _edge = edge;
    position.jumpTo(edge);
  }

  /// 拿着焦点时这一项可能变高（例如说明换成更长的一句），列表的底跟着往下挪：等这一帧排好再补一次
  @override
  void didUpdateWidget(TvListEdge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_focused) WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        _focused = focused;
        _edge = null;
        _reveal();
      },
      child: widget.child,
    );
  }
}
