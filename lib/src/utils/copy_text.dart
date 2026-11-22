import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 把 [text] 放进剪贴板，并提示一句「已复制」。
Future<void> copyText(BuildContext context, String text) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) SnackBarUtil.show(S.of(context).copied, context: context);
}
