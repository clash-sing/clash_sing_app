import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// 写不全的一行字（[child] 里的那段文字被省略号截断）：鼠标停着时显示 [message]。写得全时不出。
///
/// 写没写全在鼠标移上来的那一刻才看，列表里有几百行也不多花排版。只在鼠标操作的平台上有；
/// 读屏读的是整行自己的名称，这里不重复。
class FullTextTip extends StatefulWidget {
  const FullTextTip({super.key, required this.message, required this.child});

  final String message;
  final Widget child;

  @override
  State<FullTextTip> createState() => _FullTextTipState();
}

class _FullTextTipState extends State<FullTextTip> {
  bool _cut = false;

  /// [child] 里有没有一段文字没写全。
  bool _isCut() {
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
      child: Tooltip(message: _cut ? widget.message : '', excludeFromSemantics: true, child: widget.child),
    );
  }
}
