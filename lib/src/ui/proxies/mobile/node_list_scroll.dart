import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// 最上面完整露着的节点，和它离列表上边多远。
typedef _Top = ({String tag, double inset});

/// 一份节点列表停在哪：那时的排法、第几次的顺序、滚了多少，最上面是哪个节点（在最开头时没有）。
typedef _Spot = ({Object layout, int order, double pixels, _Top? top});

/// 节点列表的滚动位置：换了排法（单列、多列、几列、行高）、测速结果让顺序变了以后，最上面露着的
/// 还是同一个节点。
///
/// 同一个节点在不同的排法里离开头的距离不一样，只留着像素的话，换完看到的是别的节点；像素超过
/// 新排法的长度时先是一片空白，再弹回来。所以换排法时按节点找新的位置，在排版的同一帧里摆好。
///
/// 换到别的组再回来（这一份拆掉重建）时排法没变就回到原来的像素，变了也按节点找。[id] 是这一份
/// 列表的身份，位置按它存。
class NodeListScope extends StatefulWidget {
  NodeListScope({required this.id, required this.builder}) : super(key: ValueKey(id));

  final Object id;
  final Widget Function(NodeListScroll scroll) builder;

  @override
  State<NodeListScope> createState() => _NodeListScopeState();
}

class _NodeListScopeState extends State<NodeListScope> {
  final _scroll = NodeListScroll._();
  PageStorageBucket? _bucket;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (PrimaryScrollController.shouldInherit(context, Axis.vertical)) {
      _scroll._primary = PrimaryScrollController.maybeOf(context);
    }
    if (_bucket != null) return;
    _bucket = PageStorage.maybeOf(context);
    _scroll._saved = _bucket?.readState(context, identifier: widget.id) as _Spot?;
  }

  @override
  void deactivate() {
    // 拆掉之前记：再晚一点，列表里排着的行就不在了
    if (_scroll._spot case final spot?) _bucket?.writeState(context, spot, identifier: widget.id);
    super.deactivate();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_scroll);
}

/// [NodeListScope] 里那份列表用的控制器。每次建列表时先 [arrange]，再把它交给列表。
class NodeListScroll extends ScrollController {
  NodeListScroll._() : super(keepScrollOffset: false);

  /// 触控的平台上，没给控制器的列表归页面的主滚动控制器（翻页键找它）。这份列表自己带了控制器，
  /// 照样挂上去。
  ScrollController? _primary;

  _Spot? _saved;
  _NodeListPosition? _position;
  Object? _layout;
  int _order = 0;
  List<String?> _tags = const [];
  int _step = 1;

  /// 新建的列表从多少像素开始。
  double _start = 0;

  /// 要摆到最上面的节点；摆好以后是 null。
  _Top? _aim;

  /// 上一次摆好时最上面是谁、停在多少像素。没有再滚过的话接着用它：窗口来回拖几次，不会因为
  /// 每次取一排里的第一个而越走越偏。
  ({_Top top, double pixels})? _landed;

  /// 列表现在是什么排法（[layout] 相同就是每个节点的位置都一样）、每一块是哪个节点（[tags]，不是
  /// 节点的是 null）。[step] 是列表里隔几块算一项：行间的空隙自己占一块的列表是 2。[order] 变了
  /// 就是排法没变、节点的先后变了：最上面那个节点留在原处，露出来的那半行也不动。
  NodeListScroll arrange({required Object layout, required List<String?> tags, int step = 1, int order = 0}) {
    if (layout != _layout || order != _order) {
      if (_spot ?? _saved case final from?) {
        _aim = switch (from.top) {
          final top? when from.layout != layout => (tag: top.tag, inset: 0),
          final top? when from.order != order => top,
          _ => null,
        };
        _start = _aim == null ? from.pixels : 0;
        // 行数、行高都没变时，换了先后的列表自己不会重新排版
        final sliver = _position?._sliver;
        if (_aim != null && sliver != null && sliver.attached) sliver.markNeedsLayout();
      }
      _saved = null;
      _layout = layout;
      _order = order;
    } else if (!listEquals(tags, _tags)) {
      // 换了排序方式、节点多了少了：同一个像素上已经是别的节点
      _landed = null;
    }
    _tags = tags;
    _step = step;
    return this;
  }

  _Spot? get _spot {
    final position = _position, layout = _layout;
    if (position == null || layout == null) return null;
    final pixels = position.pixels;
    final landed = _landed;
    return (
      layout: layout,
      order: _order,
      pixels: pixels,
      top: landed != null && landed.pixels == pixels ? landed.top : _topAt(position._sliver, pixels),
    );
  }

  _Top? _topAt(RenderSliverMultiBoxAdaptor? sliver, double pixels) {
    if (sliver == null || pixels <= 0) return null;
    for (var child = sliver.firstChild; child != null; child = sliver.childAfter(child)) {
      final index = sliver.indexOf(child);
      final offset = sliver.childScrollOffset(child) ?? -1;
      if (index % _step != 0 || offset < pixels - 0.5) continue;
      if (_tags.elementAtOrNull(index ~/ _step) case final tag?) return (tag: tag, inset: offset - pixels);
    }
    return null;
  }

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _NodeListPosition(this, physics: physics, context: context, initialPixels: _start, oldPosition: oldPosition);

  @override
  void attach(ScrollPosition position) {
    super.attach(position);
    _primary?.attach(position);
  }

  @override
  void detach(ScrollPosition position) {
    _primary?.detach(position);
    super.detach(position);
  }
}

class _NodeListPosition extends ScrollPositionWithSingleContext {
  _NodeListPosition(
    this._scroll, {
    required super.physics,
    required super.context,
    super.initialPixels,
    super.oldPosition,
  }) : super(keepScrollOffset: false);

  final NodeListScroll _scroll;
  RenderSliverMultiBoxAdaptor? _sliver;
  int _tries = 0;
  bool _moved = false;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    // 刚建好、刚换了排法或顺序：位置在这一帧里摆好。返回 false 就按新的位置再排一次。行高不一的列表要
    // 排到那一块附近才知道它在哪，试几次；框架最多让试 10 次
    if ((!haveDimensions || _scroll._aim != null) && _tries < 6) {
      _sliver = _findSliver();
      final aim = _scroll._aim;
      final index = aim == null ? -1 : _scroll._tags.indexOf(aim.tag);
      final offset = index < 0 ? null : _offsetOf(index * _scroll._step);
      final wanted = offset == null ? pixels : offset - aim!.inset;
      final to = wanted.clamp(minScrollExtent, maxScrollExtent);
      if ((to - pixels).abs() > 0.01) {
        _tries++;
        _moved = haveDimensions;
        correctPixels(to);
        return false;
      }
    }
    _tries = 0;
    _scroll._position = this;
    if (_scroll._aim case final top?) {
      _scroll._landed = (top: top, pixels: pixels);
      _scroll._aim = null;
    }
    final done = super.applyContentDimensions(minScrollExtent, maxScrollExtent);
    if (_moved) {
      _moved = false;
      // 还在滑：从新的位置接着滑，不然下一帧又回到原来的位置
      activity!.applyNewDimensions();
    }
    return done;
  }

  RenderSliverMultiBoxAdaptor? _findSliver() {
    RenderSliverMultiBoxAdaptor? found;
    void visit(RenderObject object) {
      if (found != null) return;
      if (object is RenderSliverMultiBoxAdaptor) {
        found = object;
      } else {
        object.visitChildren(visit);
      }
    }

    context.storageContext.findRenderObject()?.visitChildren(visit);
    return found;
  }

  /// 第 [index] 块离开头多远。它还没有排出来时按排出来的那些估计。
  double? _offsetOf(int index) {
    final sliver = _sliver;
    final last = sliver?.lastChild;
    if (sliver == null || last == null) return null;
    for (RenderBox? child = last; child != null; child = sliver.childBefore(child)) {
      if (sliver.indexOf(child) == index) return sliver.childScrollOffset(child);
    }
    final built = sliver.indexOf(last);
    return built == 0 ? null : sliver.childScrollOffset(last)! / built * index;
  }
}
