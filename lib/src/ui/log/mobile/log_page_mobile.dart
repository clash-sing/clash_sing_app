import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class LogPageMobile extends StatefulWidget {
  const LogPageMobile({super.key});

  @override
  State<LogPageMobile> createState() => _LogPageMobileState();
}

class _LogPageMobileState extends State<LogPageMobile> {
  @override
  void initState() {
    super.initState();
    // 页面经 ResponsiveLayout 的 LayoutBuilder 在 layout 阶段挂载，
    // 此时同步修改 provider 会触发 Riverpod "building 时修改" 断言，
    // 故延迟到第一帧渲染完成后再开始监听
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (sl<VpnBloc>().state.proxyState is ProxyStarted) {
        if (!context.read<LogCubit>().state.isListening) {
          context.read<LogCubit>().beginListening();
        }
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final logState = context.watch<LogCubit>().state;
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
              tooltip: S.of(context).clearLogs,
              onPressed: () {
                context.read<LogCubit>().clearLogs();
              },
            ),
          if (running)
            IconButton(
              icon: Icon(!logState.isListening ? Icons.play_arrow : Icons.pause),
              tooltip: logState.isListening ? S.of(context).pauseLogs : S.of(context).resumeLogs,
              onPressed: () {
                if (logState.isListening) {
                  context.read<LogCubit>().pauseListening();
                } else {
                  context.read<LogCubit>().beginListening();
                }
              },
            ),
          IconButton(
            icon: const Icon(Icons.filter_list),
            tooltip: S.of(context).filterLogLevel,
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
    // 在页面上下文捕获 Cubit：菜单/对话框位于 overlay，无法读取页面级 BlocProvider
    final logCubit = context.read<LogCubit>();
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
          child: BlocBuilder<LogCubit, LogState>(
            // 菜单内容位于 overlay 路由中,不会随页面重建;
            // 直接用页面级 Cubit 实例订阅,不依赖 overlay 的祖先 BlocProvider
            bloc: logCubit,
            buildWhen: (prev, curr) =>
                prev.levelFilters[logLevel] != curr.levelFilters[logLevel],
            builder: (context, state) {
              final checked = state.levelFilters[logLevel];
              return CheckboxListTile(
                value: checked,
                title: Text(' ${logLevel.name}'),
                // 切换后不关闭菜单,过滤立即生效;点击菜单外部即可关闭
                onChanged: (bool? newValue) {
                  logCubit.onFilterChanged(logLevel, newValue!);
                },
              );
            },
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLogList(BuildContext context, AppColors appColors, LogState logState) {
    // 已连接但还没有日志：给一句说明，不留白屏
    if (logState.logs.isEmpty) {
      return Center(child: Text(S.of(context).noLogs));
    }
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
