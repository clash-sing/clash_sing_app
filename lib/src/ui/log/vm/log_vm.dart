import 'dart:async';

import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'dart:io' as io;

part 'log_vm.g.dart';

class LogState {
  LogState({required this.isListening, required this.logs, required this.levelFilters});
  final bool isListening;
  final List<SingBoxLog> logs;
  final Map<LogLevel, bool> levelFilters;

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

class SingBoxLog {
  final String log;
  final LogLevel? level;
  const SingBoxLog({required this.log, required this.level});
}

@riverpod
class LogVM extends _$LogVM {
  // 保存日志流订阅（直连 GetIt 中的 FlutterSingBox 单例）
  StreamSubscription<List<ClientLog>>? subscription;

  @override
  LogState build() {
    ref.onDispose(() {
      subscription?.cancel();
      subscription = null;
    });
    final logLevel = SettingsStorage().logLevel;
    final logLevels = LogLevel.values.toList();
    if (logLevel == null || logLevel == LogLevel.off) {
      logLevels.removeWhere((element) => element == LogLevel.off);
    } else {
      logLevels.removeWhere((element) => element.index < logLevel.index);
    }

    return LogState(
      isListening: false,
      logs: [],
      levelFilters: {for (var level in logLevels) level: true},
    );
  }

  void _listenLogs(List<ClientLog> newLogs) {
    if (newLogs.isNotEmpty) {
      for (final ClientLog log in newLogs) {
        final replaceAnsiLog = (io.Platform.isAndroid || io.Platform.isIOS)
            ? log.message.replaceAll(ansiEscapeRegex, '')
            : log.message;
        // final levelIndex = LogLevel.values.indexWhere(
        //   (logLevel) => replaceAnsiLog.startsWith(logLevel.name),
        // );
        if (log.level >= 0) {
          final logLevel = LogLevel.values[7 - log.level];
          if (state.levelFilters[logLevel] == true) {
            state = state.copyWith(
              logs: [
                ...state.logs,
                SingBoxLog(
                  log: (io.Platform.isAndroid || io.Platform.isIOS)
                      ? replaceAnsiLog.substring(logLevel.name.length)
                      : replaceAnsiLog,
                  level: logLevel,
                ),
              ],
            );
          }
        } else {
          state = state.copyWith(
            logs: [
              ...state.logs,
              SingBoxLog(log: replaceAnsiLog, level: null),
            ],
          );
        }
      }
    }
  }

  void clearLogs() {
    state = state.copyWith(logs: []);
  }

  void beginListening() {
    if (subscription == null) {
      subscription = sl<FlutterSingBox>().logStream.listen(_listenLogs);
    } else {
      subscription!.resume();
    }
    state = state.copyWith(isListening: true);
  }

  void pauseListening() {
    subscription?.pause();
    state = state.copyWith(isListening: false);
  }

  void onFilterChanged(LogLevel logLevel, bool isChecked) {
    final newLevelFilters = Map<LogLevel, bool>.from(state.levelFilters);
    newLevelFilters[logLevel] = isChecked;
    state = state.copyWith(levelFilters: newLevelFilters);
  }
}
