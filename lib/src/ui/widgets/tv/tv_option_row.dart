import 'dart:async';

import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_card.dart';
import 'tv_style.dart';

/// 行内选值：一行左边写这是什么，右边一排能拿焦点的选项（胶囊），现在用的那个是深蓝底。
/// 左右键在选项之间走，确认键选中；不再为两三个值弹一层对话框。
///
/// 这一行本身不拿焦点，只是面板色的一块（在一组拼块里时按 [radius] 画）。从上一行或下一行
/// 按方向键进来时，焦点落在现在用的那个选项上，不按几何落到离得最近的那个：
/// 一进来就看得到现在是什么，按确认键等于不改。选项放不下一行时折到下一行（右对齐）。
///
/// 方向键由这一行自己处理，不交给按几何找最近项的默认规则：
/// - 左右键按选项的先后走，折行了也能走到下一行的选项；走到头就停在这一行（交给默认规则会
///   跳到别的行：各行的选项靠右排，最左边的选项对不齐）。
/// - 上下键离开这一行，按整行的范围找紧挨着的上一行或下一行。选项靠右排，按选项自己的位置找，
///   会越过选项对不上的下一行，落到更远处整行宽的一项上。
class TvOptionRow<T> extends StatefulWidget {
  const TvOptionRow({
    super.key,
    required this.title,
    required this.options,
    required this.value,
    required this.onPick,
    this.radius,
    this.autofocus = false,
  });

  final String title;

  /// 每个选项：显示的字和对应的值
  final List<(String, T)> options;

  /// 现在用的值
  final T value;

  /// 按确认键选中某个选项时调用（只挪焦点不调用）
  final ValueChanged<T> onPick;

  /// 在一组拼块里的圆角
  final BorderRadius? radius;

  /// 出现时把焦点交给现在用的那个选项（页面的默认焦点）
  final bool autofocus;

  @override
  State<TvOptionRow<T>> createState() => _TvOptionRowState<T>();
}

class _TvOptionRowState<T> extends State<TvOptionRow<T>> {
  final List<FocusNode> _nodes = [];

  void _syncNodes() {
    while (_nodes.length < widget.options.length) {
      _nodes.add(FocusNode(debugLabel: 'tv-option-${_nodes.length}'));
    }
    while (_nodes.length > widget.options.length) {
      final node = _nodes.removeLast();
      WidgetsBinding.instance.addPostFrameCallback((_) => node.dispose());
    }
  }

  int get _current => widget.options.indexWhere((o) => o.$2 == widget.value);

  /// 焦点从别的行进到这一行时，交给现在用的那个选项，并把整行滚进屏幕
  /// （默认只滚到拿焦点的选项露出来，这一行的上下边会被切掉）
  void _onRowFocus(bool hasFocus) {
    if (!hasFocus) return;
    final current = _tapped ?? _current;
    if (current >= 0) {
      final target = _nodes[current];
      if (!target.hasPrimaryFocus) target.requestFocus();
    }
    // 两个方向各确认一次：只在这一边露不全时才滚
    Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
    Scrollable.ensureVisible(context, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
  }

  /// 点按（空鼠）从行外选中的那个：焦点进这一行时交给它，不交给旧的当前项
  int? _tapped;

  /// 选中第 [index] 个。遥控器按确认键时焦点已经在它上面。点按时它先要焦点再选中，
  /// 焦点在稍后的微任务里才生效；这时值还没换，进行时的重定向会把焦点交给旧的当前项，
  /// 所以先记下按的是哪个，焦点生效后就清掉。
  void _pick(int index) {
    if (!_nodes[index].hasPrimaryFocus) {
      _tapped = index;
      scheduleMicrotask(() => _tapped = null);
    }
    widget.onPick(widget.options[index].$2);
  }

  KeyEventResult _onRowKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final index = _nodes.indexWhere((n) => n.hasPrimaryFocus);
    if (index < 0) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.arrowRight) {
      final forward = (key == LogicalKeyboardKey.arrowRight) == (Directionality.of(context) == TextDirection.ltr);
      final next = index + (forward ? 1 : -1);
      if (next >= 0 && next < _nodes.length) _nodes[next].requestFocus();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown) {
      final down = key == LogicalKeyboardKey.arrowDown;
      final target = _nearestOutside(_nodes[index], down: down);
      if (target == null) return KeyEventResult.ignored;
      FocusTraversalPolicy.defaultTraversalRequestFocusCallback(
        target,
        alignmentPolicy: down
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// 这一行上面（或下面）离得最近的一项：先比上下的距离（按整行的范围算），
  /// 一样近时比和现在这个选项左右的距离。
  FocusNode? _nearestOutside(FocusNode from, {required bool down}) {
    final box = context.findRenderObject();
    final scope = from.nearestScope;
    if (box is! RenderBox || !box.attached || scope == null) return null;
    final row = box.localToGlobal(Offset.zero) & box.size;
    final at = from.rect;
    FocusNode? best;
    var bestDy = double.infinity;
    var bestDx = double.infinity;
    for (final node in scope.traversalDescendants) {
      if (_nodes.contains(node)) continue;
      final r = node.rect;
      final dy = down ? r.top - row.bottom : row.top - r.bottom;
      // 和这一行有重叠的不算（例如包着这一行的东西）
      if (dy < -0.5) continue;
      final dx = r.left > at.right ? r.left - at.right : (at.left > r.right ? at.left - r.right : 0.0);
      if (dy < bestDy - 0.5 || (dy <= bestDy + 0.5 && dx < bestDx)) {
        best = node;
        bestDy = dy;
        bestDx = dx;
      }
    }
    return best;
  }

  @override
  void dispose() {
    for (final node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _syncNodes();
    final tone = AppTone.of(context);
    final current = _current;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: _onRowFocus,
      onKeyEvent: _onRowKey,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: TvStyle.optionRowExtent),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tone.card,
            borderRadius: widget.radius ?? const BorderRadius.all(Radius.circular(TvStyle.radius)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 6, 8, 6),
            child: Row(
              children: [
                Text(
                  widget.title,
                  style: TextStyle(fontSize: TvStyle.title, fontWeight: FontWeight.w700, height: 1.3, color: tone.ink),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < widget.options.length; i++)
                        // 读屏：按钮、一组里只能选一个；读出行名和选项名
                        Semantics(
                          button: true,
                          inMutuallyExclusiveGroup: true,
                          selected: i == current,
                          label: widget.title,
                          child: TvCard(
                            focusNode: _nodes[i],
                            autofocus: widget.autofocus && i == (current < 0 ? 0 : current),
                            capsule: true,
                            selected: i == current,
                            // 能按的项都按胶囊按钮的高度；左右留 16，选项最多的一行（日志等级）
                            // 在正常字号下排得下一行
                            minHeight: TvStyle.chipHeight,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                            onActivate: () => _pick(i),
                            // 套一层 Row：块有最小高度，单独一个 Text 会贴着上边，Row 把它上下居中
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.options[i].$1,
                                  maxLines: 1,
                                  style: const TextStyle(fontWeight: FontWeight.w600, height: 1.25),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
