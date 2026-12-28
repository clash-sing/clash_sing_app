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

  LogCubit({FlutterSingBox? singBox, DateTime Function()? now, this.resident = false, bool? stripLevelPrefix})
    : _singBox = singBox ?? sl<FlutterSingBox>(),
      _now = now ?? DateTime.now,
      _stripLevelPrefix = stripLevelPrefix ?? (io.Platform.isAndroid || io.Platform.isIOS),
      super(_initialState());

  final DateTime Function() _now;

  /// 手机上内核给的每一行开头带着级别名和颜色码：去掉。默认按平台；测试里可以指定。
  final bool _stripLevelPrefix;

  /// 暂停着：收到的日志直接丢掉。
  ///
  /// 不用订阅自己的暂停：日志流是广播流，暂停期间的事件会在订阅里一直攒着，没有上限；
  /// 桌面上这一份是常驻的，暂停以后离开日志页，会一直攒到下一次回来。
  bool _paused = false;

  /// 常驻的那一份（桌面：从开始连接就收，断开以后留着，日志页开很久）。它暂停时直接丢掉
  /// 新来的行，并且最多留 [maxLogs] 行：否则暂停着离开日志页会一直攒，内存只增不减。
  /// 随页面新建的那一份（手机、平板、TV）不是这样：暂停用订阅自己的暂停，继续以后补回来；
  /// 不设行数上限。
  final bool resident;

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
    } else if (!resident) {
      _subscription!.resume();
    }
    _paused = false;
    emit(state.copyWith(isListening: true));
  }

  void pauseListening() {
    if (resident) {
      _paused = true;
    } else if (!(_subscription?.isPaused ?? true)) {
      // 已经暂停着就不再叠一层：订阅的暂停是计数的，叠了两层要继续两次才恢复
      _subscription?.pause();
    }
    emit(state.copyWith(isListening: false));
  }

  /// 按现在设置里的日志级别重新定可选的级别：新出现的级别默认打开，原来有的保留用户的选择，
  /// 设置里已经不输出的级别拿掉。用户关掉的级别即使设置里已经不输出也留着（仍是关着）：
  /// 它已经收下的行继续不显示，筛选里也还能重新打开。
  ///
  /// 这一份状态随页面新建时，每次进页面都按设置重算；常驻的那一份（桌面）要在每次开始连接时
  /// 调一次，否则在设置里改了级别，新级别的行会一直被丢掉。
  void refreshLevels() {
    final fresh = _initialState().levelFilters;
    final merged = {
      for (final level in LogLevel.values)
        if (fresh.containsKey(level) || state.levelFilters[level] == false) level: state.levelFilters[level] ?? true,
    };
    if (mapEquals(merged, state.levelFilters)) return;
    emit(state.copyWith(levelFilters: merged));
  }

  /// 加一行应用自己的记录（不是内核的日志），例如连接失败的原因。不受级别筛选和暂停影响：
  /// 它是人来看日志要找的那一行。
  void addLocal(String message, {LogLevel level = LogLevel.error}) {
    final log = SingBoxLog(log: message, level: level, time: _now());
    _local[log] = true;
    _append([log]);
  }

  /// [addLocal] 加的那几行：按行对象本身认，行被丢掉以后这里也不再拿着它。
  final _local = Expando<bool>();

  void _append(List<SingBoxLog> added) {
    if (added.isEmpty) return;
    final all = [...state.logs, ...added];
    emit(
      state.copyWith(
        logs: resident && all.length > maxLogs ? all.sublist(all.length - maxLogs) : all,
      ),
    );
  }

  void clearLogs() {
    emit(state.copyWith(logs: const []));
  }

  /// 筛选只管看得到哪些行（见 [visibleLogs]）：关掉一个级别，已经收下的这一级的行不删，
  /// 重新打开以后还在。关掉期间来的这一级的行不收（见 [_onLogs]）。
  void onFilterChanged(LogLevel logLevel, bool isChecked) {
    final newLevelFilters = Map<LogLevel, bool>.from(state.levelFilters);
    newLevelFilters[logLevel] = isChecked;
    emit(state.copyWith(levelFilters: newLevelFilters));
  }

  /// 按现在的级别筛选显示出来的行（日志页的列表和「复制全部」都用它）。应用自己加的行
  /// （[addLocal]）和没有级别的行不受筛选影响。
  List<SingBoxLog> get visibleLogs => visibleOf(state.logs);

  /// [rows] 里按现在的级别筛选显示出来的行。
  List<SingBoxLog> visibleOf(List<SingBoxLog> rows) => [for (final log in rows) if (_visible(log)) log];

  bool _visible(SingBoxLog log) => log.level == null || state.levelFilters[log.level] != false || _local[log] == true;

  /// 常驻的那一份最多留这么多行；超过以后丢最旧的。
  static const int maxLogs = 5000;

  void _onLogs(List<ClientLog> newLogs) {
    if (newLogs.isEmpty || _paused) return;
    final isMobile = _stripLevelPrefix;
    final time = _now();
    // 一批日志攒成一次状态更新：每行发一次的话，每行都要复制整张表、重建一次列表
    final added = <SingBoxLog>[];
    // 一条认不出（级别越界等）时，它前面已经收下的行照样留下
    try {
      for (final log in newLogs) {
        final replaceAnsiLog = isMobile
            ? log.message.replaceAll(ansiEscapeRegex, '')
            : log.message;
        // 级别在已知范围之外的（内核以后加了新级别）当成没有级别的一行，不让它把这一批打断
        if (log.level >= 0 && 7 - log.level >= 0 && 7 - log.level < LogLevel.values.length) {
          final logLevel = LogLevel.values[7 - log.level];
          if (state.levelFilters[logLevel] == true) {
            added.add(
              SingBoxLog(
                log: isMobile
                    // 开头确实是级别名才切掉；不是的（内核没带前缀的行）原样留着
                  ? (_hasLevelPrefix(replaceAnsiLog, logLevel.name)
                        ? replaceAnsiLog.substring(logLevel.name.length)
                        : replaceAnsiLog)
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
    } finally {
      _append(added);
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    _subscription = null;
    return super.close();
  }

  /// [line] 的开头是不是级别名 [name] 这个词：后面紧跟着字母的（Information…）是正文，不是前缀。
  static bool _hasLevelPrefix(String line, String name) {
    if (!line.toUpperCase().startsWith(name.toUpperCase())) return false;
    if (line.length == name.length) return true;
    return !RegExp(r'[A-Za-z]').hasMatch(line[name.length]);
  }
}
