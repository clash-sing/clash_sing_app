import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// TV 日志页：顶部操作行（清空/播放暂停/过滤）+ 全屏日志列表（自动滚底，
/// 焦点不进列表——日志条目为纯 Text 不可聚焦）。过滤用 AlertDialog
/// （showMenu 在 D-pad 下焦点体验不稳）。
class LogPageTv extends ConsumerStatefulWidget {
  const LogPageTv({super.key});

  @override
  ConsumerState<LogPageTv> createState() => _LogPageTvState();
}

class _LogPageTvState extends ConsumerState<LogPageTv> {
  final ScrollController _controller = ScrollController();

  /// 上次 build 时的日志条数：仅日志增长才跳底，避免 toggle/过滤等
  /// 无关 rebuild 把用户上翻的位置拽回底部
  int _lastLogCount = 0;

  @override
  void initState() {
    super.initState();
    // 与 mobile 版一致：页面经 ResponsiveLayout 在 layout 阶段挂载，
    // 同步修改 provider 会触发 Riverpod "building 时修改" 断言，
    // 故延迟到第一帧渲染完成后再启动监听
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
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logState = context.watch<LogCubit>().state;
    // ProxyState 密封类，用 is 判断代替存量 == 常量比较；仅 proxyState 变化重建
    final running =
        context.select<VpnBloc, ProxyState>((bloc) => bloc.state.proxyState)
        is ProxyStarted;
    // 新日志到达（条数增长）且内核运行中 → 滚到底；无关 rebuild
    // （toggle/过滤等）不动滚动位置
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (logState.logs.length > _lastLogCount &&
          mounted &&
          running &&
          _controller.hasClients) {
        _controller.jumpTo(_controller.position.maxScrollExtent);
      }
      _lastLogCount = logState.logs.length;
    });
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).logs),
        actions: [
          // 清空：无日志时禁用
          IconButton(
            key: const ValueKey('tv-log-clear'),
            iconSize: 28,
            padding: const EdgeInsets.all(12),
            icon: const Icon(Icons.clear_all),
            onPressed: logState.logs.isEmpty
                ? null
                : () => context.read<LogCubit>().clearLogs(),
          ),
          // 播放/暂停监听：内核未运行时禁用
          IconButton(
            key: const ValueKey('tv-log-toggle'),
            iconSize: 28,
            padding: const EdgeInsets.all(12),
            icon: Icon(!logState.isListening ? Icons.play_arrow : Icons.pause),
            onPressed: running
                ? () => logState.isListening
                      ? context.read<LogCubit>().pauseListening()
                      : context.read<LogCubit>().beginListening()
                : null,
          ),
          IconButton(
            key: const ValueKey('tv-log-filter'),
            iconSize: 28,
            padding: const EdgeInsets.all(12),
            icon: const Icon(Icons.filter_list),
            onPressed: () => _showFilterDialog(context),
          ),
        ],
      ),
      body: IndexedStack(
        index: running ? 1 : 0,
        children: [
          Center(child: Text(S.of(context).serviceNotRunning)),
          ListView.builder(
            controller: _controller,
            padding: const EdgeInsets.all(16),
            itemCount: logState.logs.length,
            itemBuilder: (context, index) =>
                _buildLogLine(context, logState.logs[index]),
          ),
        ],
      ),
    );
  }

  /// 单条日志渲染：级别前缀按 AppColors 着色 + 正文，字号 bodyLarge。
  /// 与 mobile 版差异：无 SelectionArea（TV 无文本选择场景）。
  Widget _buildLogLine(BuildContext context, SingBoxLog singBoxLog) {
    final appColors = Theme.of(context).extension<AppColors>()!;
    // 级别色 switch 照抄 mobile 版（log_page_mobile.dart）
    final Color? levelColor = switch (singBoxLog.level) {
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
            text: '${singBoxLog.log}\r',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontStyle: levelColor == null ? FontStyle.italic : null,
            ),
          ),
        ],
      ),
      // TV 远距可读：整体字号抬到 bodyLarge，span 未指定的字号继承此处
      style: Theme.of(context).textTheme.bodyLarge,
    );
  }

  /// 级别过滤对话框：逐级复选，勾选即时写入过滤表、不关闭对话框
  /// （mobile 版同款即时生效语义）。
  void _showFilterDialog(BuildContext context) {
    // 在页面上下文捕获 Cubit：对话框位于 overlay，无法读取页面级 BlocProvider
    final logCubit = context.read<LogCubit>();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(S.of(context).logs),
        content: SizedBox(
          width: 360,
          // 级别共 9 项，小屏/大字号下可能超高，纵向滚动
          // （同 settings_page_tv 选项对话框的处理）
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final level in LogLevel.values)
                  // 对话框位于 overlay 路由中，不随页面重建；
                  // 须自订阅 provider 才能在勾选后即时刷新复选框
                  // （照抄 mobile 版菜单项的 Consumer 模式）
                  BlocBuilder<LogCubit, LogState>(
                    // 对话框位于 overlay 路由中，不随页面重建；
                    // 直接用页面级 Cubit 实例订阅，不依赖 overlay 祖先 BlocProvider
                    bloc: logCubit,
                    buildWhen: (prev, curr) =>
                        prev.levelFilters[level] != curr.levelFilters[level],
                    builder: (context, state) {
                      final checked = state.levelFilters[level];
                      return CheckboxListTile(
                        // VM 语义：levelFilters[level]==true 才显示，缺 key 视为未勾选；
                        // 兜底 false 同时满足非 tristate 的非 null 断言
                        value: checked ?? false,
                        title: Text(level.name),
                        onChanged: (bool? newValue) {
                          logCubit.onFilterChanged(level, newValue!);
                        },
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(S.of(context).ok),
          ),
        ],
      ),
    );
  }
}
