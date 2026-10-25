import 'dart:async';
import 'dart:io' as io;

import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'log_state.dart';

/// 日志中枢：订阅内核 logStream、级别过滤与暂停/恢复（替代原 LogVM）。
class LogCubit extends Cubit<LogState> {
  final FlutterSingBox _singBox;
  StreamSubscription<List<ClientLog>>? _subscription;

  LogCubit({FlutterSingBox? singBox})
    : _singBox = singBox ?? sl<FlutterSingBox>(),
      super(_initialState());

  static LogState _initialState() {
    final logLevel = SettingsStorage().logLevel;
    final logLevels = LogLevel.values.toList();
    if (logLevel == null || logLevel == LogLevel.off) {
      logLevels.removeWhere((element) => element == LogLevel.off);
    } else {
      logLevels.removeWhere((element) => element.index < logLevel.index);
    }
    return LogState(
      isListening: false,
      logs: const [],
      levelFilters: {for (final level in logLevels) level: true},
    );
  }

  void beginListening() {
    if (_subscription == null) {
      _subscription = _singBox.logStream.listen(_onLogs);
    } else {
      _subscription!.resume();
    }
    emit(state.copyWith(isListening: true));
  }

  void pauseListening() {
    _subscription?.pause();
    emit(state.copyWith(isListening: false));
  }

  void clearLogs() {
    emit(state.copyWith(logs: const []));
  }

  void onFilterChanged(LogLevel logLevel, bool isChecked) {
    final newLevelFilters = Map<LogLevel, bool>.from(state.levelFilters);
    newLevelFilters[logLevel] = isChecked;
    emit(state.copyWith(levelFilters: newLevelFilters));
  }

  void _onLogs(List<ClientLog> newLogs) {
    if (newLogs.isEmpty) return;
    for (final log in newLogs) {
      final isMobile = io.Platform.isAndroid || io.Platform.isIOS;
      final replaceAnsiLog = isMobile
          ? log.message.replaceAll(ansiEscapeRegex, '')
          : log.message;
      if (log.level >= 0) {
        final logLevel = LogLevel.values[7 - log.level];
        if (state.levelFilters[logLevel] == true) {
          emit(
            state.copyWith(
              logs: [
                ...state.logs,
                SingBoxLog(
                  log: isMobile
                      ? replaceAnsiLog.substring(logLevel.name.length)
                      : replaceAnsiLog,
                  level: logLevel,
                ),
              ],
            ),
          );
        }
      } else {
        emit(
          state.copyWith(
            logs: [
              ...state.logs,
              SingBoxLog(log: replaceAnsiLog, level: null),
            ],
          ),
        );
      }
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    _subscription = null;
    return super.close();
  }
}
