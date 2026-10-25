import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/ui/log/vm/log_vm.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class LogPageMobile extends ConsumerStatefulWidget {
  const LogPageMobile({super.key});

  @override
  ConsumerState<LogPageMobile> createState() => _LogPageMobileState();
}

class _LogPageMobileState extends ConsumerState<LogPageMobile> {
  @override
  void initState() {
    super.initState();
    // 页面经 ResponsiveLayout 的 LayoutBuilder 在 layout 阶段挂载，
    // 此时同步修改 provider 会触发 Riverpod "building 时修改" 断言，
    // 故延迟到第一帧渲染完成后再开始监听
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (sl<VpnBloc>().state.proxyState is ProxyStarted) {
        if (!ref.read(logVMProvider).isListening) {
          ref.read(logVMProvider.notifier).beginListening();
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final logState = ref.watch(logVMProvider);
    // 仅 proxyState 变化重建；clientStatus 高频流量更新不触发日志页重建
    final running =
        context.select<VpnBloc, ProxyState>((bloc) => bloc.state.proxyState)
        is ProxyStarted;
    final appColors = Theme.of(context).extension<AppColors>()!;
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).logs),
        actions: [
          if (logState.logs.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.clear_all),
              onPressed: () {
                ref.read(logVMProvider.notifier).clearLogs();
              },
            ),
          if (running)
            IconButton(
              icon: Icon(!logState.isListening ? Icons.play_arrow : Icons.pause),
              onPressed: () {
                if (logState.isListening) {
                  ref.read(logVMProvider.notifier).pauseListening();
                } else {
                  ref.read(logVMProvider.notifier).beginListening();
                }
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
        index: running ? 1 : 0,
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
          child: Consumer(
            // 菜单内容位于 overlay 路由中,不会随页面重建;
            // 需自订阅 provider 才能在不关闭菜单的情况下即时刷新复选框
            builder: (context, ref, _) {
              final bool? checked =
                  ref.watch(logVMProvider.select((state) => state.levelFilters[logLevel]));
              return CheckboxListTile(
                value: checked,
                title: Text(' ${logLevel.name}'),
                // 切换后不关闭菜单,过滤立即生效;点击菜单外部即可关闭
                onChanged: (bool? newValue) {
                  ref.read(logVMProvider.notifier).onFilterChanged(logLevel, newValue!);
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
}
