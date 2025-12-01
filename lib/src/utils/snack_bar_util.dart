
import 'package:flutter/material.dart';

// 1. 定义一个全局的 GlobalKey
// 这个 key 将持有 ScaffoldMessenger 的状态，允许我们从任何地方访问它。
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

class SnackBarUtil {
  static const Duration defaultDuration = Duration(seconds: 4);

  /// 显示一个标准的 SnackBar
  static void show(String message, {Duration duration = defaultDuration, SnackBarAction? action}) {
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        action: action,
      ),
    );
  }

  /// 显示一个表示错误的 SnackBar
  static void showError(String message, {Duration duration = defaultDuration, SnackBarAction? action}) {
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(message, style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.red.shade700, // 使用醒目的错误颜色
        duration: duration,
        action: action,
      ),
    );
  }

  /// 显示一个表示成功的 SnackBar
  static void showSuccess(String message, {Duration duration = defaultDuration, SnackBarAction? action}) {
    scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(message, style: TextStyle(color: Colors.white)),
        backgroundColor: Colors.green.shade700, // 使用醒目的成功颜色
        duration: duration,
        action: action,
      ),
    );
  }

}

