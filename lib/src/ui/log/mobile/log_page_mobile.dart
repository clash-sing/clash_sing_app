import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/ui/log/vm/log_vm.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';

class LogPageMobile extends ConsumerStatefulWidget {
  const LogPageMobile({super.key});

  @override
  ConsumerState<LogPageMobile> createState() => _LogPageMobileState();
}

class _LogPageMobileState extends ConsumerState<LogPageMobile> {
  ProviderContainer? _container;

  @override
  Widget build(BuildContext context) {
    _container = ProviderScope.containerOf(context, listen: false);
    final logState = ref.watch(logVMProvider);
    final appColors = Theme.of(context).extension<AppColors>()!;
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).logs),
        actions: [
          if (logState.logs.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear_all),
              onPressed: () {
                setState(() {
                  ref.read(logVMProvider.notifier).clearLogs();
                });
              },
            ),
          if (ref.watch(stateWrapperVMProvider).state == ProxyState.started)
            IconButton(
              icon: Icon(!logState.isListening ? Icons.play_arrow : Icons.pause),
              onPressed: () {
                setState(() {
                  if (logState.isListening) {
                    ref.read(logVMProvider.notifier).pauseListening();
                  } else {
                    ref.read(logVMProvider.notifier).beginListening();
                  }
                });
              },
            ),
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () {
              _showLevelFilterMenu(context, logState);
            },
          ),
        ],
      ),
      body: IndexedStack(
        index: (ref.watch(stateWrapperVMProvider).state == ProxyState.started) ? 1 : 0,
        children: [
          Center(child: Text(S.of(context).serviceNotRunning)),
          _buildLogList(context, appColors, logState),
        ],
      ),
    );
  }

  void _showLevelFilterMenu(BuildContext context, LogState logState) {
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
      items: logState.levelFilters.keys.map((logLevel) {
        return PopupMenuItem<void>(
          onTap: null,
          child: StatefulBuilder(
            builder: (context, setState) {
              return CheckboxListTile(
                value: logState.levelFilters[logLevel],
                title: Text(' ${logLevel.name}'),
                onChanged: (bool? newValue) {
                  ref.read(logVMProvider.notifier).onFilterChanged(logLevel, newValue!);
                  context.pop();
                },
              );
            },
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLogList(BuildContext context, AppColors appColors, LogState logState) {
    return SelectionArea(
      child: ListView.separated(
        padding: const EdgeInsets.all(8),
        separatorBuilder: (BuildContext context, int index) => const Divider(),
        itemCount: logState.logs.length,
        itemBuilder: (BuildContext context, int index) {
          final singBoxLog = logState.logs[index];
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
  void dispose() {
    _container?.invalidate(logVMProvider);
    super.dispose();
  }
}
