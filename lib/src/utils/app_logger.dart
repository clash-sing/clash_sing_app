import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';

abstract final class AppLogger {
  static final Logger _logger = Logger(
    printer: PrettyPrinter(dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart),
  );

  /// 正式包里让 [debugPrint] 不写系统日志：它在正式包里照样输出，插件用它打印导入、连接的过程，
  /// 里面可能有订阅地址、节点地址和密码。每个入口（界面、后台更新）一开始就调一次。
  static void muteDebugPrint({bool release = kReleaseMode}) {
    if (release) debugPrint = (message, {wrapWidth}) {};
  }

  static void d(Object? message, {String? tag}) {
    _logger.d(tag != null ? '[$tag] ${_getMessageString(message)}' : _getMessageString(message));
  }

  static void i(String message, {String? tag}) {
    _logger.i(tag != null ? '[$tag] ${_getMessageString(message)}' : _getMessageString(message));
  }

  static void w(String message, {String? tag, Object? error, StackTrace? stackTrace}) {
    _logger.w(
      tag != null ? '[$tag] ${_getMessageString(message)}' : _getMessageString(message),
      error: error,
      stackTrace: stackTrace ?? (error is Error ? error.stackTrace : null),
    );
  }

  static void e(String message, {Object? error, StackTrace? stackTrace, String? tag}) {
    _logger.e(
      tag != null ? '[$tag] ${_getMessageString(message)}' : _getMessageString(message),
      error: error,
      stackTrace: stackTrace ?? (error is Error ? error.stackTrace : null),
    );
  }

  static String _getMessageString(Object? message) {
    return message == null
        ? '<null message>'
        : message is String
        ? message
        : message.toString();
  }
}
