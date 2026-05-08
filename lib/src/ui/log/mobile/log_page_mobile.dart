import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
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
  final List<LogLevel> _logLevels = [...LogLevel.values];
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
        final levelIndex = LogLevel.values.indexWhere(
          (logLevel) => replaceAnsiLog.startsWith(logLevel.name),
        );
        if (levelIndex >= 0) {
          final logLevel = LogLevel.values[levelIndex];
          if (_logLevels.contains(logLevel)) {
            logs.add(
              _SingBoxLog(log: replaceAnsiLog.substring(logLevel.name.length), level: logLevel),
            );
          }
        } else {
          logs.add(_SingBoxLog(log: replaceAnsiLog, level: null));
        }
      }
      if (mounted) {
        setState(() {});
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
          if (logs.isNotEmpty)
            IconButton(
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
              _showLevelFilterMenu(context);
            },
          ),
        ],
      ),
      body: IndexedStack(
        index: (proxyState == ProxyState.started) ? 1 : 0,
        children: [
          Center(child: Text(S.of(context).serviceNotRunning)),
          _buildLogList(context, appColors),
        ],
      ),
    );
  }

  void _showLevelFilterMenu(BuildContext context) {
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
      items: LogLevel.values.map((logLevel) {
        return PopupMenuItem<void>(
          onTap: null,
          child: StatefulBuilder(
            builder: (context, setState) {
              return CheckboxListTile(
                value: _logLevels.contains(logLevel),
                title: Text(' ${logLevel.name}'),
                onChanged: (bool? newValue) {
                  setState(() {
                    if (newValue == true) {
                      _logLevels.add(logLevel);
                    } else {
                      _logLevels.remove(logLevel);
                    }
                  });
                },
              );
            },
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLogList(BuildContext context, AppColors appColors) {
    return SelectionArea(
      child: ListView.separated(
        padding: const EdgeInsets.all(8),
        separatorBuilder: (BuildContext context, int index) => const Divider(),
        itemCount: logs.length,
        itemBuilder: (BuildContext context, int index) {
          final singBoxLog = logs[index];
          Color? levelColor = switch (singBoxLog.level) {
            LogLevel.trace => Theme.of(context).colorScheme.onSurface,
            LogLevel.debug => appColors.logDebug,
            LogLevel.info => appColors.logInfo,
            LogLevel.warn => appColors.logWarn,
            LogLevel.error || LogLevel.fatal || LogLevel.panic => appColors.logError,
            _ => null,
          };
          return Text.rich(
            TextSpan(
              children: [
                if (levelColor != null && singBoxLog.level != null)
                  TextSpan(
                    text: '${singBoxLog.level!.name} ',
                    style: TextStyle(fontWeight: FontWeight.bold, color: levelColor),
                  ),
                TextSpan(
                  text: '${singBoxLog.log}\u000D',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurface,
                    fontStyle: levelColor == null ? FontStyle.italic : null,
                  ),
                ),
              ],
            ),
          );
        },
      ),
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
  final LogLevel? level;
  const _SingBoxLog({required this.log, required this.level});
}
