import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxy_tile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:material_ui/material_ui.dart';

/// 展开的代理组列表里的一项。
class GroupOption {
  const GroupOption({
    required this.tag,
    required this.label,
    this.current,
    this.isGroup = false,
    this.delay = 0,
    this.tested = false,
  });

  final String tag;

  /// 显示的名字（组名加节点数）。
  final String label;

  /// 这个组当前用的节点；不是组时为 null。
  final String? current;

  /// 这一项是一个组，不是节点。
  final bool isGroup;

  /// 延迟（毫秒）和有没有测过，写法和节点页一样（见 [LatencyText]）。
  final int delay;
  final bool tested;

  GroupOption withLatency(({int delay, bool tested}) latency) => GroupOption(
    tag: tag,
    label: label,
    current: current,
    isGroup: isGroup,
    delay: latency.delay,
    tested: latency.tested,
  );
}

/// 主页的代理组在原地展开：各个组从「代理组」那一行的下沿滑出来，排成两列。
///
/// 组多的时候列表限高三行半，在里面滚；上下还有内容的那一边淡出去。
/// 收起是展开倒着走，用同一条曲线。
class HomeGroupPicker extends StatefulWidget {
  const HomeGroupPicker({
    super.key,
    required this.open,
    required this.options,
    required this.selected,
    required this.onSelect,
    this.trim = 0,
  });

  /// 比最多能露出的高度再矮这么多。主页用它让展开后的页面正好停在一行的边上（见主页的
  /// `_trimFor`）；上下两头本来就有渐隐，矮一点不影响「下面还有」的提示。
  final double trim;

  final bool open;
  final List<GroupOption> options;
  final int selected;
  final ValueChanged<int> onSelect;

  static double get itemHeight => pointerExtent(52);

  /// 最多露出六行整的和半行。那半行是故意留的：告诉人下面还有。
  static const double maxRows = 6.5;

  /// [count] 项、系统字号 [scale] 倍时，列表不被裁的话露出多高：项不多时是全部，多了是
  /// [maxRows] 行。只有行高跟着字号放大，行与行之间的缝不变。主页算页面停在哪里用的也是它。
  static double listHeight(int count, double scale) {
    final rows = (count + 1) ~/ 2;
    if (rows <= 0) return 0;
    final item = itemHeight * scale;
    final all = rows * item + (rows - 1) * Tiles.gap;
    final most = item * maxRows + Tiles.gap * maxRows.floor();
    return math.min(all, most);
  }

  /// 展开期间列表的高度变了（字号调小、订阅更新后项少了）：主页的裁剪量是按展开那一刻的
  /// 高度 [listThen] 定的，对现在的高度 [listNow] 可能太大，收到「至少留一行」。高度没变时
  /// 原样返回：那是主页算好的，页面停在哪里靠的就是它。
  static double trimWithin(double trim, {required double listThen, required double listNow, required double item}) {
    if (listNow == listThen) return trim;
    final keep = math.min(listNow, item);
    return trim.clamp(0.0, math.max(0.0, listNow - keep));
  }

  @override
  State<HomeGroupPicker> createState() => _HomeGroupPickerState();
}

class _HomeGroupPickerState extends State<HomeGroupPicker> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Motion.open,
    reverseDuration: Motion.close,
    value: widget.open ? 1 : 0,
  );
  late final Animation<double> _t = CurvedAnimation(parent: _c, curve: Motion.slide, reverseCurve: Motion.slide.flipped);
  late final _scroll = ScrollController(onAttach: _onAttach, onDetach: _onDetach);
  bool _above = false;
  bool _below = false;

  /// 现在建的是第几行到第几行（含两头）。组多的订阅有几百项：只建看得见的，上下各多留两行
  /// （滚一下不会露白，键盘焦点往下走也有下一行可去）。null 是还没量过，先按最多露出的高度算。
  int _firstRow = 0;
  int? _lastRow;

  /// 上下各多建几行。
  static const _spareRows = 2;
  final _listKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_updateFades);
  }

  @override
  void didUpdateWidget(HomeGroupPicker old) {
    super.didUpdateWidget(old);
    if (old.open != widget.open) {
      final still = MediaQuery.disableAnimationsOf(context);
      if (widget.open) {
        // 滚到选中项那里的事在 [_onAttach] 里做：带动画展开时，这一帧滚动区还没挂上
        still ? _c.value = 1 : _c.forward();
      } else {
        still ? _c.value = 0 : _c.reverse();
      }
    }
  }

  /// 滚动区挂上了（展开开始，或者一开始就是展开的）：这一帧排完，滚到选中的组附近，
  /// 再按滚到的位置算要建哪几行、哪一头渐隐。
  void _onAttach(ScrollPosition _) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _revealSelected();
      _updateFades();
    });
  }

  /// 滚动区卸掉了（收起走完）：下一次展开从头开始，上一次滚到哪里、建了哪几行都不算数。
  /// 这里不能 setState（正在卸载）；下一次展开时 build 会重跑，用的就是这些值。
  void _onDetach(ScrollPosition _) {
    _firstRow = 0;
    _lastRow = null;
    _above = false;
    _below = false;
  }

  /// 展开时滚到当前选中的组附近。
  void _revealSelected() {
    if (!mounted || !_scroll.hasClients || widget.selected < 0) return;
    final p = _scroll.position;
    if (!p.hasContentDimensions) return;
    final row = widget.selected ~/ 2;
    // 选中的那一行上面留一行（看得出上面还有）；可视区不到两行时少留，选中行要整行在里面
    final lead = (p.viewportDimension - _itemHeight).clamp(0.0, _itemHeight);
    final target = row * (_itemHeight + Tiles.gap) - lead;
    _scroll.jumpTo(target.clamp(0.0, p.maxScrollExtent));
  }

  void _updateFades() {
    if (!_scroll.hasClients) return;
    final p = _scroll.position;
    if (!p.hasContentDimensions) return;
    // Mac 上到头还能再拉一段：那一段里按停在头上算。行数一变就要重排，重排会把拉出去的这一段收回来
    final at = p.pixels.clamp(p.minScrollExtent, p.maxScrollExtent);
    final above = at > 2;
    final below = at < p.maxScrollExtent - 2;
    final extent = _itemHeight + Tiles.gap;
    final first = math.max(0, (at / extent).floor() - _spareRows);
    final last = ((at + p.viewportDimension) / extent).floor() + _spareRows;
    if (above != _above || below != _below || first != _firstRow || last != _lastRow) {
      setState(() {
        _above = above;
        _below = below;
        _firstRow = first;
        _lastRow = last;
      });
    }
  }

  double _scale = 1;
  double get _itemHeight => HomeGroupPicker.itemHeight * _scale;

  @override
  void dispose() {
    _scroll.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    // 主页让它矮多少，是从列表实际露出的高度里减（项不多时列表本来就不到上限）。
    // 不自己留下限：主页是按这个高度算页面停在哪里的，这里多撑一点，页面就多滚一点
    final full = HomeGroupPicker.listHeight(widget.options.length, _scale);
    final maxHeight = math.max(full - widget.trim, 0.0);
    // 内容高度、能露出的高度变了（项数变了、字号变了、主页让它矮一点）：滚动位置不一定动，
    // 这一帧排完再按新的尺寸算一次要建哪几行、哪一头渐隐
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _updateFades();
    });
    final scroller = ConstrainedBox(
        // 加上、去掉遮罩时里面的滚动区要是同一个（带着它的滚动位置），所以用 GlobalKey 挂着
        key: _listKey,
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          controller: _scroll,
          // 一点都露不出来时（很矮的屏幕），看不见的选项不接键盘焦点，也不进读屏
          child: ExcludeFocus(
           excluding: maxHeight < 1,
           child: ExcludeSemantics(
            excluding: maxHeight < 1,
            child: SlideGrid(
            count: widget.options.length,
            columns: 2,
            selected: widget.selected,
            firstRow: _firstRow,
            lastRow: _lastRow ?? (maxHeight / (_itemHeight + Tiles.gap)).floor() + _spareRows,
            itemHeight: _itemHeight,
            joinTop: true,
            joinBottom: true,
            // 读屏：名字，这个组当前用的节点（画面上的副行），延迟
            labelOf: (i) => [
              widget.options[i].label,
              if (widget.options[i].current != null) S.of(context).a11yVia(widget.options[i].current!),
              spokenLatency(S.of(context), delay: widget.options[i].delay, tested: widget.options[i].tested),
            ].join(S.of(context).a11ySeparator),
            onSelect: widget.onSelect,
            itemBuilder: (context, i, selected) {
              final o = widget.options[i];
              return Padding(
                // 左边 18：和上面代理组那一行的字起点对齐
                padding: const EdgeInsets.fromLTRB(18, 0, 10, 0),
                child: Align(
                  alignment: Alignment.centerLeft,
                  // 颜色按选中直接取：过渡由 SlideGrid 来做（深蓝滑到哪里，哪里露出选中的样子）
                  child: NodeTileBody(
                    name: o.label,
                    via: o.current,
                    delay: o.delay,
                    tested: o.tested,
                    selected: selected,
                  ),
                ),
              );
            },
          ),
           ),
          ),
        ),
    );
    // 上下都没有更多内容时不加遮罩（和 EdgeFade 一样：需要时才开）
    final list = !_above && !_below
        ? scroller
        : ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (rect) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                _above ? Colors.transparent : Colors.black,
                Colors.black,
                Colors.black,
                _below ? Colors.transparent : Colors.black,
              ],
              stops: [0, 34 / rect.height, 1 - 34 / rect.height, 1],
            ).createShader(rect),
            child: scroller,
          );
    return AnimatedBuilder(
      animation: _t,
      builder: (context, child) {
        if (_c.value == 0) return const SizedBox.shrink();
        return ClipRect(
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: _t.value,
            child: Transform.translate(offset: Offset(0, -14 * (1 - _t.value)), child: child),
          ),
        );
      },
      // 上面留一道缝，收起时跟着一起消失，不会留下双倍的缝
      child: Padding(padding: const EdgeInsets.only(top: Tiles.gap), child: list),
    );
  }
}
