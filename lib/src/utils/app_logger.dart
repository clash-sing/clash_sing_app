import 'package:logger/logger.dart';

abstract final class AppLogger {
  static final Logger _logger = Logger(
    printer: PrettyPrinter(dateTimeFormat: DateTimeFormat.onlyTimeAndSinceStart),
  );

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
