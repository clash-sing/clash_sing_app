import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_focus.dart';
import 'tv_style.dart';

/// 电视对话框里的文字：放得下时就是文字本身；放不下时（系统字号放得很大）自己滚动，
/// 下面的按钮一直露着。放在 `Flexible` 里用。
///
/// 放不下时文字能拿焦点（和日志列表一样，里面一圈描边、不放大）：从按钮按 ↑ 到文字上，
/// ↑↓ 滚动，滚到底再按 ↓ 回到按钮。放得下时拿不到焦点，遥控器只在按钮之间走。
class TvScrollText extends StatefulWidget {
  const TvScrollText({super.key, required this.child});

  final Widget child;

  @override
  State<TvScrollText> createState() => _TvScrollTextState();
}

class _TvScrollTextState extends State<TvScrollText> {
  final ScrollController _controller = ScrollController();
  final FocusNode _node = FocusNode(debugLabel: 'tv-scroll-text');

  /// 文字放不下
  bool _overflows = false;

  @override
  void dispose() {
    _controller.dispose();
    _node.dispose();
    super.dispose();
  }

  bool _onMetrics(ScrollMetricsNotification notification) {
    final overflows = notification.metrics.maxScrollExtent > 0;
    if (overflows != _overflows) setState(() => _overflows = overflows);
    return false;
  }

  /// ↑↓ 一次滚三行，看得见的高度放不下三行时少滚几行（至少一行）；到头了交给方向遍历（回到按钮）
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowDown => 1,
      _ => 0,
    };
    if (delta == 0 || !_controller.hasClients) return KeyEventResult.ignored;
    final position = _controller.position;
    final line = MediaQuery.textScalerOf(context).scale(TvStyle.body) * 1.5;
    // 滚的行数不超过整行露得出来的行数，不然中间有的行一次都露不全；上边的内边距 8 占掉一点高度
    final step = line * ((position.viewportDimension - 8) / line).floor().clamp(1, 3);
    final target = math.min(math.max(position.pixels + delta * step, position.minScrollExtent), position.maxScrollExtent);
    if (target == position.pixels) return KeyEventResult.ignored;
    _controller.jumpTo(target);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _node,
      canRequestFocus: _overflows,
      skipTraversal: !_overflows,
      onKeyEvent: _onKey,
      onFocusChange: (_) => setState(() {}),
      child: TvSurface(
        focused: _node.hasFocus,
        grow: false,
        color: const Color(0x00000000),
        radius: const BorderRadius.all(Radius.circular(16)),
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: _onMetrics,
          child: SingleChildScrollView(
            controller: _controller,
            // 放不下时给描边留出位置，字不贴着它
            padding: _overflows ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8) : EdgeInsets.zero,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
