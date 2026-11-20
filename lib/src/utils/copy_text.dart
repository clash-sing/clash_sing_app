import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 把 [text] 放进剪贴板，并提示一句「已复制」。
Future<void> copyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) SnackBarUtil.show(S.of(context).copied, context: context);
}

/// 用鼠标右键点 [child]，复制它代表的那段文字（节点名、出口 IP）。
///
/// 这些地方的左键已经有别的用处（选节点、遮蔽地址），桌面上最顺手的复制方式是右键。
/// [text] 为 null 时不响应（没有内容可复制，或者内容被遮蔽了）。
class CopyOnSecondaryTap extends StatelessWidget {
  const CopyOnSecondaryTap({super.key, required this.text, required this.child});

  final String? text;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    if (text == null || text.isEmpty) return child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onSecondaryTap: () => copyText(context, text),
      child: child,
    );
  }
}
