part of 'log_cubit.dart';

/// 日志页状态：监听开关、日志条目与级别过滤。
final class LogState extends Equatable {
  final bool isListening;
  final List<SingBoxLog> logs;
  final Map<LogLevel, bool> levelFilters;

  const LogState({
    required this.isListening,
    required this.logs,
    required this.levelFilters,
  });

  @override
  List<Object?> get props => [isListening, logs, levelFilters];

  LogState copyWith({
    bool? isListening,
    List<SingBoxLog>? logs,
    Map<LogLevel, bool>? levelFilters,
  }) {
    return LogState(
      isListening: isListening ?? this.isListening,
      logs: logs ?? this.logs,
      levelFilters: levelFilters ?? this.levelFilters,
    );
  }
}

/// UI 展示用日志条目。
class SingBoxLog {
  final String log;
  final LogLevel? level;
  const SingBoxLog({required this.log, required this.level});
}
