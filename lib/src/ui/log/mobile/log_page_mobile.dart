import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_constants.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class LogPageMobile extends ConsumerStatefulWidget {
  const LogPageMobile({super.key});

  @override
  ConsumerState<LogPageMobile> createState() => _LogPageMobileState();
}

class _LogPageMobileState extends ConsumerState<LogPageMobile> {
  final List<_SingBoxLog> logs = [];
  final List<String> _logTags = [..._LevelTag.allTags()];
  // 保存取消监听的函数
  ProviderSubscription<AsyncValue<List<String>>>? subscription;

  @override
  void initState() {
    super.initState();
  }

  void _listenLogs(AsyncValue<List<String>>? previous, AsyncValue<List<String>> next) {
    final List<String>? newLogs = next.value;
    if (newLogs?.isNotEmpty == true) {
      for (final String log in newLogs!) {
        final replaceAnsiLog = log.replaceAll(ansiEscapeRegex, '');
        final levelIndex = _LevelTag.allTags().indexWhere((tag) => replaceAnsiLog.startsWith(tag));
        if (levelIndex >= 0) {
          final level = _LevelTag.allTags()[levelIndex];
          if (_logTags.contains(level)) {
            logs.add(_SingBoxLog(log: replaceAnsiLog.substring(level.length), level: level));
          }
        } else {
          logs.add(_SingBoxLog(log: replaceAnsiLog, level: ''));
        }
      }
      if (mounted) {
        setState(() {
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ProxyState proxyState = ref.watch(proxyStateStreamProvider).requireValue;
    final appColors = Theme.of(context).extension<AppColors>()!;
    if (subscription == null || subscription?.closed == true) {
      subscription = ref.listenManual(logStreamProvider, _listenLogs);
      subscription?.pause();
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).logs),
        actions: [
          if (logs.isNotEmpty) IconButton(
            icon: const Icon(Icons.clear_all),
            onPressed: () {
              setState(() {
                logs.clear();
              });
            },
          ),
          if (proxyState == ProxyState.started)
            IconButton(
              icon: Icon(subscription?.isPaused == true ? Icons.play_arrow : Icons.pause),
              onPressed: () {
                setState(() {
                  if (subscription?.isPaused == true) {
                    subscription?.resume();
                  } else {
                    subscription?.pause();
                  }
                });
              },
            ),
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () {
              _showTagFilterMenu(context);
            },
          ),
        ],
      ),
      body: _buildLogList(context, appColors),
    );
  }

  void _showTagFilterMenu(BuildContext context) {
    final RenderBox button = context.findRenderObject() as RenderBox;
    final RenderBox overlay = Overlay.of(context).context.findRenderObject() as RenderBox;
    final RelativeRect position = RelativeRect.fromRect(
      Rect.fromPoints(
        button.localToGlobal(button.size.bottomRight(Offset.zero), ancestor: overlay),
        button.localToGlobal(Offset(button.size.width, 0), ancestor: overlay),
      ),
      Offset.zero & overlay.size,
    );
    showMenu<void>(
      context: context,
      position: position,
      items: _LevelTag.allTags().map((tag) {
        return PopupMenuItem<void>(
          onTap: null,
          child: StatefulBuilder(
            builder: (context, setState) {
              return CheckboxListTile(
                value: _logTags.contains(tag),
                title: Text(tag),
                onChanged: (bool? newValue) {
                  setState(() {
                    if (newValue == true) {
                      _logTags.add(tag);
                    } else {
                      _logTags.remove(tag);
                    }
                  });
                },
              );
            }
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLogList(BuildContext context, AppColors appColors) {
    return ListView.separated(
      padding: const EdgeInsets.all(8),
      separatorBuilder: (BuildContext context, int index) => const Divider(),
      itemCount: logs.length,
      itemBuilder: (BuildContext context, int index) {
        final log = logs[index];
        TextSpan? levelSpan = switch(log.level) {
          _LevelTag.trace => TextSpan(
            text: log.level,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          _LevelTag.debug => TextSpan(
            text: log.level,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: appColors.logDebug,
            ),
          ),
          _LevelTag.info => TextSpan(
            text: log.level,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: appColors.logInfo,
            ),
          ),
          _LevelTag.warn => TextSpan(
            text: log.level,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: appColors.logWarn,
            ),
          ),
          _LevelTag.error || _LevelTag.fatal || _LevelTag.panic => TextSpan(
            text: log.level,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: appColors.logError,
            ),
          ),
          _ => null,
        };
        return RichText(
          text: TextSpan(children: [
              if (levelSpan != null) levelSpan,
              TextSpan(
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontStyle: levelSpan == null ? FontStyle.italic : null,
                ),
                text: log.log,
              ),
            ],
          ),);
      },
    );
  }

  @override
  dispose() {
    super.dispose();
    subscription?.close();
    subscription = null;
  }
}

class _SingBoxLog {
  final String log;
  final String level;
  const _SingBoxLog({required this.log, required this.level});
}

class _LevelTag {
  /// 最详细的调试信息：协议握手过程、数据包头解析
  static const String trace = 'TRACE';
  /// 开发调试信息：连接建立/断开、配置加载过程
  static const String debug = 'DEBUG';
  /// 常规运行状态：服务启动成功、端口监听信息
  static const String info = 'INFO';
  /// 非致命异常：连接超时重试、配置项弃用警告
  static const String warn = 'WARN';
  /// 功能异常：认证失败、端口占用错误
  static const String error = 'ERROR';
  /// 严重错误：核心模块初始化失败
  static const String fatal = 'FATAL';
  /// 系统崩溃：内存溢出、关键资源不可用
  static const String panic = 'PANIC';
  static List<String> allTags() => const [trace, debug, info, warn, error, fatal, panic];
}
