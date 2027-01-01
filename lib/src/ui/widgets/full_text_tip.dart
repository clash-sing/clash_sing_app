import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show KeyEvent, KeyUpEvent;
import 'package:material_ui/material_ui.dart';

/// 写不全的一行字（[child] 里的那段文字被省略号截断，或者 [partial]）：鼠标停着时显示 [message]。写得全时不出。
///
/// 用键盘把焦点移到它所在的那一行（离它最近的那个能拿焦点的祖先）时也显示，焦点离开时收起；
/// 用鼠标点了那一行拿到的焦点不算（鼠标移开后提示不留着）。
///
/// 写没写全在鼠标移上来、或那一行拿到焦点的那一刻才看，列表里有几百行也不多花排版。只在鼠标操作的平台上有；
/// 读屏读的是整行自己的名称，这里不重复。
class FullTextTip extends StatefulWidget {
  const FullTextTip({super.key, required this.message, required this.child, this.focusNode, this.partial = false});

  final String message;
  final Widget child;

  /// [child] 里本来就只写了 [message] 的一部分（例如节点名只写「|」前面那一半）：没有被截断也显示。
  final bool partial;

  /// 那一行的焦点。不给就用离它最近的那个能拿焦点的祖先；那一行的焦点在 [child] 里面
  /// （输入框自己的焦点）、外面最近的祖先拿不到焦点时给。
  final FocusNode? focusNode;

  @override
  State<FullTextTip> createState() => _FullTextTipState();
}

class _FullTextTipState extends State<FullTextTip> {
  final _tip = GlobalKey<TooltipState>();

  /// Tooltip 没有内容时直接返回 [FullTextTip.child]，有内容时外面多套一层：挪动时靠这个 key 把整棵子树原样挪过去。
  /// 不然提示有无一换，里面的输入框就被换成新的，焦点和输入法连接都断掉
  final _child = GlobalKey();
  bool _cut = false;

  /// 所在那一行的焦点。
  FocusNode? _row;
  bool _rowFocused = false;

  /// 提示是因为那一行拿到键盘焦点才出来的：焦点离开时收起。
  bool _shownForFocus = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _attach();
  }

  @override
  void didUpdateWidget(FullTextTip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.focusNode != oldWidget.focusNode) _attach();
  }

  void _attach() {
    // 那一行自己拿着焦点才算：外面只用来圈住一组的焦点节点（拿不到焦点）不算
    final row = isDesktopPlatform ? widget.focusNode ?? Focus.maybeOf(context) : null;
    if (row == _row) return;
    final had = _row != null;
    _row?.removeListener(_onRowFocus);
    _row = row;
    _rowFocused = row?.hasPrimaryFocus ?? false;
    row?.addListener(_onRowFocus);
    if (!had && row != null) LastInput.retain();
    if (had && row == null) LastInput.release();
  }

  @override
  void dispose() {
    if (_row != null) {
      _row!.removeListener(_onRowFocus);
      LastInput.release();
    }
    super.dispose();
  }

  void _onRowFocus() {
    final focused = _row?.hasPrimaryFocus ?? false;
    if (focused == _rowFocused) return;
    _rowFocused = focused;
    if (!focused) {
      if (_shownForFocus) {
        _shownForFocus = false;
        Tooltip.dismissAllToolTips();
      }
      return;
    }
    if (!LastInput.keyboard) return;
    final cut = _isCut();
    if (cut != _cut) setState(() => _cut = cut);
    if (!cut) return;
    // 下一帧再出：焦点从一行移到另一行时，先让上一行收起
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _rowFocused && _cut) _shownForFocus = _tip.currentState?.ensureTooltipVisible() ?? false;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// [child] 里有没有一段文字没写全。
  bool _isCut() {
    if (widget.partial) return true;
    var cut = false;
    void visit(RenderObject node) {
      if (cut) return;
      if (node is RenderParagraph && node.didExceedMaxLines) {
        cut = true;
        return;
      }
      node.visitChildren(visit);
    }

    final root = context.findRenderObject();
    if (root != null) visit(root);
    return cut;
  }

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) return widget.child;
    return MouseRegion(
      opaque: false,
      onEnter: (_) {
        final cut = _isCut();
        if (cut != _cut) setState(() => _cut = cut);
      },
      // 写得全时给空的：Tooltip 没有内容就什么都不做
      child: Tooltip(
        key: _tip,
        message: _cut ? widget.message : '',
        excludeFromSemantics: true,
        child: KeyedSubtree(key: _child, child: widget.child),
      ),
    );
  }
}

/// 最近一次操作是按键还是按下鼠标（或触摸）：分开键盘移来的焦点和点出来的焦点。
///
/// 有人 [retain] 着时才听（[FullTextTip]、窄侧栏的提示），用完 [release]。
abstract final class LastInput {
  static int _users = 0;
  static bool keyboard = false;

  static void retain() {
    if (_users++ > 0) return;
    FocusManager.instance.addEarlyKeyEventHandler(_onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  static void release() {
    if (_users == 0 || --_users > 0) return;
    FocusManager.instance.removeEarlyKeyEventHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
  }

  static KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyUpEvent) keyboard = true;
    return KeyEventResult.ignored;
  }

  static void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) keyboard = false;
  }
}
