import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'log_vm.g.dart';

class LogState {
  LogState({required this.logs, required this.levelFilters});
  final List<SingBoxLog> logs;
  final Map<LogLevel, bool> levelFilters;

  LogState copyWith({List<SingBoxLog>? logs, Map<LogLevel, bool>? levelFilters}) {
    return LogState(logs: logs ?? this.logs, levelFilters: levelFilters ?? this.levelFilters);
  }
}

class SingBoxLog {
  final String log;
  final LogLevel? level;
  const SingBoxLog({required this.log, required this.level});
}

@riverpod
class LogVM extends _$LogVM {
  @override
  LogState build() {
    final logLevel = SettingsStorage().logLevel;
    final logLevels = LogLevel.values;
    if (logLevel == null || logLevel == LogLevel.off) {
      logLevels.removeWhere((element) => element == LogLevel.off);
    } else {
      logLevels.removeWhere((element) => element.index < logLevel.index);
    }

    return LogState(logs: [], levelFilters: {for (var level in logLevels) level: true});
  }

  void startListening() {
    // ref.listen(logStreamProvider, (previous, next) {
    //   final List<String>? newLogs = next.value;
    //   if (newLogs?.isNotEmpty == true) {
    //     for (final String log in newLogs!) {
    //       final replaceAnsiLog = log.replaceAll(ansiEscapeRegex, '');
    //       final levelIndex = LogLevel.values.indexWhere(
    //         (logLevel) => replaceAnsiLog.startsWith(logLevel.name),
    //       );
    //       if (levelIndex >= 0) {
    //         final logLevel = LogLevel.values[levelIndex];
    //         state = state.copyWith(
    //           logs: [
    //             ...state.logs,
    //             SingBoxLog(log: replaceAnsiLog.substring(logLevel.name.length), level: logLevel)
    //           ],
    //         );
    //       } else {
    //         state = state.copyWith(logs: [...state.logs, SingBoxLog(log: replaceAnsiLog, level: null)]);
    //       }
    //     }
    //   }
    // });
  }
  void filterLogs(bool Function(LogLevel) levelFilter) {
    // state = state.copyWith(levelFilters: {for (var level in LogLevel.values) level: levelFilter(level)});
  }
}
