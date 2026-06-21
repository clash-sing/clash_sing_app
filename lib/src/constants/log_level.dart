import 'package:collection/collection.dart';

enum LogLevel {
  /// 无日志输出
  off('off', 'OFF', 0),

  /// 最详细的调试信息：协议握手过程、数据包头解析
  trace('trace', 'TRACE', 1),

  /// 开发调试信息：连接建立/断开、配置加载过程
  debug('debug', 'DEBUG', 2),

  /// 常规运行状态：服务启动成功、端口监听信息
  info('info', 'INFO', 3),

  /// 非致命异常：连接超时重试、配置项弃用警告
  warn('warn', 'WARN', 4),

  /// 功能异常：认证失败、端口占用错误
  error('error', 'ERROR', 5),

  /// 严重错误：核心模块初始化失败
  fatal('fatal', 'FATAL', 6),

  /// 系统崩溃：内存溢出、关键资源不可用
  panic('panic', 'PANIC', 7);

  final String level;
  final String name;
  final int severity;
  const LogLevel(this.level, this.name, this.severity);

  static LogLevel? fromString(String? level) {
    if (level == null) return null;
    return LogLevel.values.firstWhereOrNull((e) => e.level == level);
  }
}
