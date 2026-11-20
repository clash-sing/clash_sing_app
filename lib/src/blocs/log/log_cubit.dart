import 'dart:async';
import 'dart:io' as io;

import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'log_state.dart';

/// 日志中枢：订阅内核 logStream、级别过滤与暂停/恢复（替代原 LogVM）。
class LogCubit extends Cubit<LogState> {
  final FlutterSingBox _singBox;
  StreamSubscription<List<ClientLog>>? _subscription;

  LogCubit({FlutterSingBox? singBox, DateTime Function()? now})
    : _singBox = singBox ?? sl<FlutterSingBox>(),
      _now = now ?? DateTime.now,
      super(_initialState());

  final DateTime Function() _now;

  /// 暂停着：收到的日志直接丢掉。
  ///
  /// 不用订阅自己的暂停：日志流是广播流，暂停期间的事件会在订阅里一直攒着，没有上限；
  /// 桌面上这一份是常驻的，暂停以后离开日志页，会一直攒到下一次回来。
  bool _paused = false;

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
    _subscription ??= _singBox.logStream.listen(_onLogs);
    _paused = false;
    emit(state.copyWith(isListening: true));
  }

  void pauseListening() {
    _paused = true;
    emit(state.copyWith(isListening: false));
  }

  /// 按现在设置里的日志级别重新定可选的级别：新出现的级别默认打开，原来有的保留用户的选择，
  /// 设置里已经不输出的级别拿掉。
  ///
  /// 这一份状态随页面新建时，每次进页面都按设置重算；常驻的那一份（桌面）要在每次开始连接时
  /// 调一次，否则在设置里改了级别，新级别的行会一直被丢掉。
  void refreshLevels() {
    final fresh = _initialState().levelFilters;
    final merged = {for (final level in fresh.keys) level: state.levelFilters[level] ?? true};
    if (mapEquals(merged, state.levelFilters)) return;
    emit(state.copyWith(levelFilters: merged));
  }

  /// 加一行应用自己的记录（不是内核的日志），例如连接失败的原因。不受级别筛选和暂停影响：
  /// 它是人来看日志要找的那一行。
  void addLocal(String message, {LogLevel level = LogLevel.error}) {
    _append([SingBoxLog(log: message, level: level, time: _now())]);
  }

  void _append(List<SingBoxLog> added) {
    if (added.isEmpty) return;
    final all = [...state.logs, ...added];
    emit(
      state.copyWith(
        logs: all.length > maxLogs ? all.sublist(all.length - maxLogs) : all,
      ),
    );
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
    if (newLogs.isEmpty || _paused) return;
    final isMobile = io.Platform.isAndroid || io.Platform.isIOS;
    final time = _now();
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
              time: time,
            ),
          );
        }
      } else {
        added.add(SingBoxLog(log: replaceAnsiLog, level: null, time: time));
      }
    }
    _append(added);
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    _subscription = null;
    return super.close();
  }
}
