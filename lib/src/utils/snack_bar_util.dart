import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/utils/context_extensions.dart';
import 'package:material_ui/material_ui.dart';

// 1. 定义一个全局的 GlobalKey
// 这个 key 将持有 ScaffoldMessenger 的状态，允许我们从任何地方访问它。

class SnackBarUtil {
  static const Duration defaultDuration = Duration(seconds: 4);

  /// 当前 ScaffoldMessenger 的 context（位于 MaterialApp 之下，可读 Theme /
  /// Localizations）；未挂载时为 null。
  static BuildContext? get messengerContext =>
      scaffoldMessengerKey.currentContext;

  static void show(
    String message, {
    BuildContext? context,
    Duration duration = defaultDuration,
    SnackBarAction? action,
  }) {
    final snackBar = SnackBar(content: Text(message), duration: duration, action: action);
    _showSnackBar(context, snackBar);
  }

  static void showError(
    String message, {
    BuildContext? context,
    Duration duration = defaultDuration,
    SnackBarAction? action,
  }) {
    final themeContext = context ?? scaffoldMessengerKey.currentContext;
    final snackBar = SnackBar(
      content: Text(message, style: TextStyle(color: themeContext?.colorScheme.onErrorContainer)),
      backgroundColor: themeContext?.colorScheme.errorContainer,
      duration: duration,
      action: action,
    );
    _showSnackBar(context, snackBar);
  }

  static void showSuccess(
    String message, {
    BuildContext? context,
    Duration duration = defaultDuration,
    SnackBarAction? action,
  }) {
    final snackBar = SnackBar(
      content: Text(message, style: TextStyle(color: Colors.white)),
      backgroundColor: Colors.green.shade700,
      duration: duration,
      action: action,
    );
    _showSnackBar(context, snackBar);
  }

  static void _showSnackBar(BuildContext? context, SnackBar snackBar) {
    if (context != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(snackBar);
    } else {
      scaffoldMessengerKey.currentState?.showSnackBar(snackBar);
    }
  }

  /// 收起当前 SnackBar（连接前订阅更新提示完成后使用）。
  static void hideCurrent() {
    scaffoldMessengerKey.currentState?.hideCurrentSnackBar();
  }
}
