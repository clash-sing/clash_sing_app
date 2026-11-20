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

  /// 最多留这么多行；超过以后丢最旧的。日志页在桌面上会开很久，不设上限内存只增不减。
  static const int maxLogs = 5000;

  void _onLogs(List<ClientLog> newLogs) {
    if (newLogs.isEmpty) return;
    final isMobile = io.Platform.isAndroid || io.Platform.isIOS;
    // 一批日志攒成一次状态更新：每行发一次的话，每行都要复制整张表、重建一次列表
    final added = <SingBoxLog>[];
    for (final log in newLogs) {
      final replaceAnsiLog = isMobile
          ? log.message.replaceAll(ansiEscapeRegex, '')
          : log.message;
      if (log.level >= 0) {
        final logLevel = LogLevel.values[7 - log.level];
        if (state.levelFilters[logLevel] == true) {
          added.add(
            SingBoxLog(
              log: isMobile
                  ? replaceAnsiLog.substring(logLevel.name.length)
                  : replaceAnsiLog,
              level: logLevel,
            ),
          );
        }
      } else {
        added.add(SingBoxLog(log: replaceAnsiLog, level: null));
      }
    }
    if (added.isEmpty) return;
    final all = [...state.logs, ...added];
    emit(
      state.copyWith(
        logs: all.length > maxLogs ? all.sublist(all.length - maxLogs) : all,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    _subscription = null;
    return super.close();
  }
}
