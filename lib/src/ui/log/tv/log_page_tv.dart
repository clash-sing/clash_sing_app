import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_list_edge.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// TV 日志页：顶部操作行（清空/播放暂停/过滤）+ 全屏日志列表（有新日志时滚到底）。
/// 日志列表整块能拿焦点：从页头按下键进去，上下键一次滚几行，翻到最上面再按上键回到页头；
/// 按左键随时回到页头（日志一多，翻到最上面要按很多次）。
/// 拿着焦点往回翻了时（在往回看），新日志不把它拽回底部；翻回最底下又跟着新日志滚。过滤用 AlertDialog
/// （showMenu 在 D-pad 下焦点体验不稳）。
class LogPageTv extends StatefulWidget {
  const LogPageTv({super.key});

  @override
  State<LogPageTv> createState() => _LogPageTvState();
}

class _LogPageTvState extends State<LogPageTv> {
  final ScrollController _controller = ScrollController();

  /// 日志列表这一整块的焦点
  final FocusNode _listNode = FocusNode(debugLabel: 'tv-log-list');
  bool _listFocused = false;

  /// 日志列表里的上下键：一次滚几行。已经在最上面时按上键交给方向遍历（回到页头）。
  /// 左键直接回到页头，列表停在原处。
  KeyEventResult _onListKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      // 页头在列表上面：按「往上」找，落到页头的按钮上
      node.focusInDirection(TraversalDirection.up);
      return KeyEventResult.handled;
    }
    if (!_controller.hasClients) return KeyEventResult.ignored;
    final position = _controller.position;
    final step = TvStyle.label * 1.5 * 4 * MediaQuery.textScalerOf(context).scale(1);
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (position.pixels <= position.minScrollExtent) return KeyEventResult.ignored;
      _controller.jumpTo(math.max(position.minScrollExtent, position.pixels - step));
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      // 下面没有别的东西：到底了也留在这里
      _controller.jumpTo(math.min(position.maxScrollExtent, position.pixels + step));
      // 本来就在最底下时上面那一下不算滚动，没有通知：自己记一次
      _noteAtEnd();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// 上次 build 时的最后一行日志：最后一行换了才跳底，避免 toggle/过滤等
  /// 无关 rebuild 把用户上翻的位置拽回底部。不比条数：收满以后来多少丢多少，条数不再变
  SingBoxLog? _lastLog;

  /// 列表停在最底下（上一次滚动之后记下的）。新日志排版之后滚动范围已经变大，那时再比位置，
  /// 原来停在最底下的也成了「不在最底下」；所以滚动时就记下来，范围变大不改变它。
  bool _atEnd = true;

  void _noteAtEnd() {
    final position = _controller.position;
    _atEnd = position.pixels >= position.maxScrollExtent - 1;
  }

  /// 滚到最底下。列表按需建、每行不一样高，没建到的那一段高度是估的：滚过去以后范围会变，
  /// 排版之后再对一次，直到真的在最底下。中途按上键翻走了就停。
  void _followToEnd() {
    if (!mounted || !_atEnd || !_controller.hasClients) return;
    final position = _controller.position;
    if (position.pixels == position.maxScrollExtent) return;
    _controller.jumpTo(position.maxScrollExtent);
    WidgetsBinding.instance.addPostFrameCallback((_) => _followToEnd());
  }

  @override
  void initState() {
    super.initState();
    _controller.addListener(_noteAtEnd);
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
    _listNode.dispose();
    super.dispose();
  }

  // 页头右边有按钮：提示条放到页头下面（页头高 88），不盖住它们
  @override
  Widget build(BuildContext context) => TvToastTop(top: TvStyle.headerHeight + 4, child: _buildPage(context));

  Widget _buildPage(BuildContext context) {
    final logState = context.watch<LogCubit>().state;
    // 级别筛选只管看得到哪些行：关掉的级别不显示，行还留着
    final visible = context.read<LogCubit>().visibleLogs;
    // ProxyState 密封类，用 is 判断代替存量 == 常量比较；仅 proxyState 变化重建
    final running =
        context.select<VpnBloc, ProxyState>((bloc) => bloc.state.proxyState)
        is ProxyStarted;
    // 新日志到达（最后一行换了）且内核运行中 → 滚到底；无关 rebuild
    // （toggle/过滤等）不动滚动位置
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final last = logState.logs.lastOrNull;
      if (last != null && !identical(last, _lastLog) && mounted && running) {
        // 拿着焦点、又不在最底下：在往回看，不拽回去。没拿着焦点：总是跟着
        if (!_listNode.hasFocus) _atEnd = true;
        _followToEnd();
      }
      _lastLog = last;
    });
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      appBar: tvAppBar(
        context,
        title: l10n.logs,
        actions: [
          // 清空：无日志时禁用
          TvChip(
            key: const ValueKey('tv-log-clear'),
            icon: const Icon(CsIcons.deleteSweep),
            label: l10n.clearLogs,
            onActivate: logState.logs.isEmpty ? null : () => context.read<LogCubit>().clearLogs(),
          ),
          // 播放/暂停监听：内核未运行时禁用
          TvChip(
            key: const ValueKey('tv-log-toggle'),
            icon: Icon(!logState.isListening ? CsIcons.playArrow : CsIcons.pause),
            label: !logState.isListening ? l10n.resumeLogs : l10n.pauseLogs,
            onActivate: running
                ? () => logState.isListening
                      ? context.read<LogCubit>().pauseListening()
                      : context.read<LogCubit>().beginListening()
                : null,
          ),
          // 打开时焦点落在筛选上：它一直能按，按下去也不改动什么（清空按下去日志就没了）
          TvChip(
            key: const ValueKey('tv-log-filter'),
            autofocus: true,
            icon: const Icon(CsIcons.filterList),
            label: l10n.filterLogLevel,
            onActivate: () => _showFilterDialog(context),
          ),
        ],
      ),
      body: IndexedStack(
        // 断开以后收下的日志还在：留着给人看（连不上的原因就在里面），没有日志才写没连接
        index: running || logState.logs.isNotEmpty ? 1 : 0,
        children: [
          Center(
            child: Text(
              l10n.serviceNotRunning,
              style: TextStyle(fontSize: TvStyle.title, color: tone.mut),
            ),
          ),
          if (logState.logs.isEmpty || visible.isEmpty)
            Center(
              child: Text(
                // 行都在、只是全被筛掉：写「没有匹配的日志」（和手机页一样），不是一块空白
                logState.logs.isEmpty ? l10n.noLogsYet : l10n.noMatchingLogs,
                style: TextStyle(fontSize: TvStyle.title, color: tone.mut),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(TvStyle.pageX - 16, 0, TvStyle.pageX - 16, TvStyle.pageBottom - 12),
              child: Focus(
                key: const ValueKey('tv-log-list'),
                focusNode: _listNode,
                onKeyEvent: _onListKey,
                onFocusChange: (focused) {
                  if (mounted && _listFocused != focused) setState(() => _listFocused = focused);
                },
                // 拿到焦点时整块里面一圈描边（和别处的块一样），平时不带底色
                child: TvSurface(
                  focused: _listFocused,
                  grow: false,
                  color: const Color(0x00000000),
                  radius: const BorderRadius.all(Radius.circular(Tiles.outer)),
                  child: ListView.builder(
                    controller: _controller,
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    itemCount: visible.length,
                    itemBuilder: (context, index) => _buildLogLine(context, visible[index]),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// 单条日志渲染：级别前缀按 AppColors 着色 + 正文（配色同手机版），字号比手机大一档。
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
              color: AppTone.of(context).ink,
              fontStyle: levelColor == null ? FontStyle.italic : null,
            ),
          ),
        ],
      ),
      // TV 远距可读：span 未指定的字号继承此处
      style: const TextStyle(fontSize: TvStyle.label, height: 1.5),
    );
  }

  /// 级别过滤对话框：每个等级一行，确认键勾上或去掉，马上写进过滤表，不关对话框
  /// （mobile 版同款即时生效语义）。过滤表决定显示哪些行：关掉的等级不显示，也不再收新行；重新勾上，之前收下的行回来。
  /// 没有「确定」：勾选已经写进去了，按返回键关掉。
  /// 不列 OFF：内核给的等级换算过来不会落到 OFF 上，勾不勾都不影响显示什么。
  void _showFilterDialog(BuildContext context) {
    // 在页面上下文捕获 Cubit：对话框位于 overlay，无法读取页面级 BlocProvider
    final logCubit = context.read<LogCubit>();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(S.of(context).filterLogLevel),
            const SizedBox(height: 6),
            Text(
              S.of(context).tvLogFilterNote,
              style: TextStyle(fontSize: TvStyle.body, height: 1.4, fontWeight: FontWeight.w400, color: AppTone.of(context).mut),
            ),
          ],
        ),
        content: SizedBox(
          width: 360,
          // 级别共 7 项，小屏/大字号下可能超高，纵向滚动
          child: SingleChildScrollView(
            // 留出拿到焦点的级别放大的那一点：内容比对话框高、要滚动时，滚动区会切掉超出的部分
            padding: const EdgeInsets.symmetric(horizontal: TvStyle.focusGrowRoomX, vertical: TvStyle.focusGrowRoomY),
            // 级别拼成一组拼块
            child: TvTileColumn(
              tiles: [
                for (final level in LogLevel.values.where((l) => l != LogLevel.off))
                  // 对话框位于 overlay 路由中，不随页面重建；
                  // 须自订阅 provider 才能在勾选后即时刷新右边的 ✓
                  // （照抄 mobile 版菜单项的 Consumer 模式）
                  (r) => TvListEdge(
                    first: level == LogLevel.trace,
                    last: level == LogLevel.values.last,
                    child: BlocBuilder<LogCubit, LogState>(
                      // 对话框位于 overlay 路由中，不随页面重建；
                      // 直接用页面级 Cubit 实例订阅，不依赖 overlay 祖先 BlocProvider
                      bloc: logCubit,
                      buildWhen: (prev, curr) =>
                          prev.levelFilters[level] != curr.levelFilters[level],
                      builder: (context, state) {
                        final checked = state.levelFilters[level] ?? false;
                        // 电视的行：确认键切换；勾上的右边一个 ✓（缺 key 视为没勾，同 VM 语义）
                        return TvListItem(
                          radius: r,
                          // 打开时焦点落在第一个等级上
                          autofocus: level == LogLevel.trace,
                          title: Text(level.name),
                          checked: checked,
                          trailing: checked ? const Icon(CsIcons.check, size: 26) : null,
                          onActivate: () => logCubit.onFilterChanged(level, !checked),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
