import 'dart:async';
import 'dart:math' as math;

import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/search_box.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection_slide.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport, ScrollDirection, SelectedContent;
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';


/// 日志级别在面板里的叫法。级别名是 sing-box 的术语，日志每一行开头写的也是它，所以英文原词
/// 留着；中文界面在后面括注中文（「WARN（警告）」），不认识英文的人也选得对。
String logLevelLabel(S l10n, LogLevel level) {
  final gloss = l10n.logLevelGloss(level.level);
  return gloss.isEmpty ? level.name : '${level.name}（$gloss）';
}

/// 日志页的搜索：留下内容或级别名里含 [query] 的行，不分大小写，顺序不变。
/// 空的搜索词留下全部。
List<SingBoxLog> filterLogs(List<SingBoxLog> logs, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return logs;
  return [
    for (final log in logs)
      if (log.log.toLowerCase().contains(q) || (log.level?.name.toLowerCase().contains(q) ?? false)) log,
  ];
}

/// 一行日志前面的时间：时:分:秒。没有时间（旧数据）返回空串。
String logTimeLabel(DateTime? time) {
  if (time == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
}

/// 把日志拼成纯文本（一行一条：时间、级别、内容），复制用。
String logsAsText(List<SingBoxLog> logs) => [
  for (final log in logs)
    [
      if (log.time != null) logTimeLabel(log.time),
      if (log.level != null) log.level!.name,
      log.log,
    ].join(' '),
].join('\n');

/// 让日志页的搜索框拿到焦点（桌面的 Ctrl+F）：数值每加一次请求一次。
final ValueNotifier<int> logSearchRequest = ValueNotifier(0);

class LogPageMobile extends StatefulWidget {
  const LogPageMobile({super.key});

  @override
  State<LogPageMobile> createState() => _LogPageMobileState();
}

/// 没有在滚的时候，有两种情况在排版里就把位置定到最底下。别的时候和系统默认一样。
///
/// 一是换了分界的那一帧：总高度可能从几万变成一两千。二是跳到了最底下，排出末尾以后底往上缩：
/// 总高度是估出来的，会偏大。位置在这一帧里刚动过的话，框架不把它收回来，列表会空着，慢慢弹回来。
/// 原来就越过底部的（在底上回弹）不算第二种。
class _ToEndPhysics extends ScrollPhysics {
  const _ToEndPhysics(this.toEnd, {super.parent});

  final bool Function() toEnd;

  @override
  _ToEndPhysics applyTo(ScrollPhysics? ancestor) => _ToEndPhysics(toEnd, parent: buildParent(ancestor));

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) =>
      !isScrolling &&
          (toEnd() ||
              (newPosition.pixels > newPosition.maxScrollExtent && newPosition.pixels <= oldPosition.maxScrollExtent))
      ? newPosition.maxScrollExtent
      : super.adjustPositionForNewDimensions(
          oldPosition: oldPosition,
          newPosition: newPosition,
          isScrolling: isScrolling,
          velocity: velocity,
        );
}

/// 第一次排这份列表时也停在最底下。框架第一次排版不问 [ScrollPhysics]，从开头画一帧再跳到末尾，看得出来。
class _ToEndController extends ScrollController {
  _ToEndController(this.toEnd);

  final bool Function() toEnd;

  @override
  ScrollPosition createScrollPosition(ScrollPhysics physics, ScrollContext context, ScrollPosition? oldPosition) =>
      _ToEndPosition(toEnd, physics: physics, context: context, oldPosition: oldPosition);
}

class _ToEndPosition extends ScrollPositionWithSingleContext {
  _ToEndPosition(this.toEnd, {required super.physics, required super.context, super.oldPosition});

  final bool Function() toEnd;

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    final first = !haveDimensions;
    if (!super.applyContentDimensions(minScrollExtent, maxScrollExtent)) return false;
    if (!first || !toEnd() || pixels == maxScrollExtent) return true;
    // 换了位置，这一帧里重排一次；之后总高度再变由 [_ToEndPhysics] 接着停在底上
    correctPixels(maxScrollExtent);
    return false;
  }
}

class _LogPageMobileState extends State<LogPageMobile> {
  /// 搜索：只看含这几个字的行。
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';

  /// 列表停在最底下（最新一行）时，新行来了跟着往下走；往上翻着看时不拽回去，
  /// 翻回最底下再接着跟。打开页面时在最底下。
  late final _scroll = _ToEndController(() => _toEnd);
  var _follow = true;

  /// 列表里有没有选着文字。选着的时候先不跟着新行走：不然内容往上移，选中的那几行跟着离开视线。
  /// [_follow] 不变，取消选区以后该跟的接着跟。
  var _selecting = false;

  void _onSelectionChanged(SelectedContent? content) {
    final selecting = content != null && content.plainText.isNotEmpty;
    if (selecting == _selecting) return;
    _selecting = selecting;
    if (selecting) return;
    // 全选会先取消选择、马上又选上：等这一下过完还没选着才走，不然正在看的行离开视线
    scheduleMicrotask(() {
      if (!mounted || _selecting) return;
      // 选着的时候来了几千行：不排中间的
      if (_follow && _scroll.hasClients && _farFromEnd) {
        _restartNearEnd();
      } else {
        _followToEnd();
      }
    });
  }

  /// 离最底下不到一行（列表下面的留白那么多）：最后一行看得见，算到底了。
  static bool _atEnd(ScrollPosition p) => p.pixels >= p.maxScrollExtent - 24;

  /// 一往上走就不跟了，哪怕只走了几像素：还在跟的话，来一行新的就被拽回最底下，
  /// 手指、触控板正在进行的这一次滚动也跟着断掉。
  void _onScroll() {
    final p = _scroll.position;
    _follow = p.userScrollDirection != ScrollDirection.forward && _atEnd(p);
  }

  /// 列表里现在有的行。跟着最新一行时就是收下的行；往上翻着看时，收下的行因为太多从最前面丢掉的
  /// 那些还留在这里，不然每丢一行，正在看的内容就往上跑一行。
  List<SingBoxLog> _rows = const [];

  void _updateRows(List<SingBoxLog> logs) {
    // 从最前面丢掉了几行。清空过的、中间全换掉了的找不到，照收下的行来
    final dropped = (_follow && !_selecting) || logs.isEmpty ? 0 : _rows.indexOf(logs.first);
    // 一直停在上面看：留着的也有个上限
    _rows = dropped <= 0 || dropped > LogCubit.maxLogs ? logs : [..._rows.take(dropped), ...logs];
  }

  /// 列表从这一行分成两段：它和后面的往下排，前面的往上排。行高不一样，框架要知道第几行在哪，
  /// 只能从这里一行一行排过去；从最前面排起的话，收满 5000 行时到最底下要停一两秒。
  SingBoxLog? _anchor;

  /// 这一帧换了分界，而且跟着最新一行：排版时就停在最底下（见 [_ToEndPhysics]），不等排完再跳。
  bool _toEnd = false;
  late final _physics = _ToEndPhysics(() => _toEnd);

  /// 往上翻着看时换了级别筛选、搜索：正在看的是哪一行，离列表顶上多远。下一次排列表时用掉。
  (SingBoxLog, double)? _reading;

  /// 换级别筛选、搜索之前调用：记下看得见的第一行（只露出底下一点的不算，那里可能只有一条细线）。
  /// 滚着的时候不记（这一次滚动会接着走原来的路线）。
  void _keepReading() {
    if (_follow || !_scroll.hasClients || _scroll.position.isScrollingNotifier.value) return;
    (SingBoxLog, double)? first;
    for (final (log, top, height) in _laidOut()) {
      if (top + height > 13 && (first == null || top < first.$2)) first = (log, top);
    }
    _reading = first;
  }

  /// 列表里排好的行：是哪一行，顶边离列表顶上多远，多高。
  List<(SingBoxLog, double, double)> _laidOut() {
    final result = <(SingBoxLog, double, double)>[];
    void visit(Element element) {
      if (element.widget case IndexedSemantics(key: ObjectKey(value: final SingBoxLog log))) {
        final box = element.renderObject;
        if (box is RenderBox && box.attached && box.hasSize) {
          final top = box.localToGlobal(Offset.zero, ancestor: RenderAbstractViewport.of(box)).dy;
          result.add((log, top, box.size.height));
        }
        return;
      }
      element.visitChildElements(visit);
    }

    _scroll.position.context.notificationContext?.visitChildElements(visit);
    return result;
  }

  /// 换了筛选以后，让正在看的那一行（没有留下来的话，是它后面留下来的第一行）还在原来的高度；
  /// 它后面一行都没有留下来就到最底下。没有记下来时返回 null，照平常的分法。
  int? _anchorAtReading(List<SingBoxLog> logs) {
    final reading = _reading;
    _reading = null;
    if (reading == null || _follow || !_scroll.hasClients) return null;
    final (row, y) = reading;
    final from = _rows.indexOf(row);
    if (from < 0) return null;
    final later = Set<SingBoxLog>.identity()..addAll(_rows.skip(from));
    final at = logs.indexWhere(later.contains);
    if (at < 0) {
      _anchor = null;
      _toEnd = true;
      return null;
    }
    _anchor = logs[at];
    // 分界那一行从 0 开始往下排；它是第一行时上面有 4 的留白
    _scroll.position.correctPixels(at == 0 ? math.max(0, 4 - y) : -y);
    return at;
  }

  /// 分界往后的行没有铺满一屏，最底下空着一块：从最后几屏重新排起，停在最底下。
  void _fillEnd(List<SingBoxLog> logs) {
    if (!mounted || !_scroll.hasClients || identical(_anchor, logs.first)) return;
    final p = _scroll.position;
    if (p.maxScrollExtent > 0 || p.isScrollingNotifier.value) return;
    setState(() {
      _anchor = null;
      _toEnd = true;
    });
  }

  /// 分在第几行。人在看的时候尽量不换：换了，内容在屏幕上的位置就变了。
  int _anchorIn(List<SingBoxLog> logs) {
    // 分界往后的行至少铺满一屏（一行连同细线不低于 20），不然最底下会空一块
    final screen = (MediaQuery.sizeOf(context).height / 20).ceil();
    if (_anchorAtReading(logs) case final int at) return at;
    var at = _anchor == null ? -1 : logs.indexOf(_anchor!);
    if (at < 0 && _anchor != null) {
      // 被筛掉了：换成它后面还在的第一行
      final from = _rows.indexOf(_anchor!);
      if (from >= 0) {
        final later = Set<SingBoxLog>.identity()..addAll(_rows.skip(from));
        at = logs.indexWhere(later.contains);
      }
    }
    // 跟着最新一行时分界离得太远（离开这一页以后来了几千行）：到最底下要把中间的都排一遍，换近一点
    // 还在滚（甩到底、在底上回弹）的时候不换：这一次滚动会接着走原来的路线，把列表带到很远的地方
    final moving = _scroll.hasClients && _scroll.position.isScrollingNotifier.value;
    final far = _follow && !_selecting && !moving && logs.length - at > 10 * screen;
    // 行数不到一屏那么多，但行高、已经铺满了：往上翻着看时不换
    final filled = at >= 0 && !_follow && _scroll.hasClients && _scroll.position.maxScrollExtent > 0;
    if (at < 0 || far || (logs.length - at < screen && !filled)) {
      at = math.max(0, logs.length - 2 * screen);
      if (_follow && !_selecting) _toEnd = true;
    }
    _anchor = logs[at];
    return at;
  }

  /// 去最上面：从第一行开始往下排，中间的不用排。
  void _toStart() {
    setState(() => _anchor = _rows.first);
    _scroll.jumpTo(0);
    // 放在跳完以后：内容只比一屏多一点时，跳的那一下会被当成「还在最底下」（见 _onScroll）
    _follow = false;
  }

  /// 离最底下很远：到那里要把中间的行都排一遍。
  bool get _farFromEnd => _scroll.position.extentAfter > 10 * _scroll.position.viewportDimension;

  /// 从最后几屏重新排起，再到最底下：中间的不用排。
  void _restartNearEnd() {
    // 正在甩的先停住，不然重排以后从很远的地方弹回来
    _scroll.jumpTo(_scroll.offset);
    _follow = true;
    setState(() => _anchor = null);
    // 总高度是估出来的：排出新的行以后底可能又往下挪，再补几次，停在真正的最后一行
    WidgetsBinding.instance.addPostFrameCallback((_) => _followToEnd(asked: true));
  }

  /// [asked]：选着文字也去（人按了 End，或者已经从最后几屏重新排起）。
  void _followToEnd({int tries = 3, bool asked = false}) {
    if (!mounted || !_scroll.hasClients) return;
    final p = _scroll.position;
    // 列表短到一屏以内：已经没有「往上翻着看」的位置，回到跟着最新一行（没有滚动，监听里改不到）
    if (p.maxScrollExtent <= p.minScrollExtent) _follow = true;
    // 列表变短、位置被挪到了新的底部（这样挪不通知监听）：和自己滚到底一样，接着跟
    if (p.pixels >= p.maxScrollExtent) _follow = true;
    if (!_follow || (_selecting && !asked) || p.pixels >= p.maxScrollExtent) return;
    p.jumpTo(p.maxScrollExtent);
    // 列表的行是按需排的，总高度是估出来的：跳到底以后排出了新的行，底可能又往下挪了一点
    if (tries > 1) WidgetsBinding.instance.addPostFrameCallback((_) => _followToEnd(tries: tries - 1, asked: asked));
  }

  /// 整页的键盘焦点（鼠标操作的平台）：日志的行自己不接焦点，打开这一页时焦点先放在这里，翻页的键才有人接。
  late final _pageFocus = FocusNode(skipTraversal: true, onKeyEvent: _onPageKey);

  /// 列表的键盘焦点：点过列表以后在它上面（选中文字用的就是它）。
  final _listFocus = FocusNode();
  bool _showing = false;

  /// PageUp、PageDown、Home、End、上下方向键翻日志。走法和滚轮是同一条路（[ScrollPosition.pointerScroll]）：
  /// 往上一点就不跟着最新一行，回到最底下接着跟。
  KeyEventResult _onPageKey(FocusNode node, KeyEvent event) {
    final keys = HardwareKeyboard.instance;
    if (event is KeyUpEvent ||
        !_scroll.hasClients ||
        keys.isShiftPressed ||
        keys.isControlPressed ||
        keys.isAltPressed ||
        keys.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    // Home、End 在搜索框里是移动光标
    final typing = _searchFocus.hasFocus;
    // 上下键在页头的按钮上是换焦点
    final reading = node.hasPrimaryFocus || _listFocus.hasPrimaryFocus;
    final p = _scroll.position;
    // 一行和一页多少，和框架的滚动快捷键一样
    final page = p.viewportDimension * 0.8;
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.pageUp => -page,
      LogicalKeyboardKey.pageDown => page,
      LogicalKeyboardKey.arrowUp when reading => -50.0,
      LogicalKeyboardKey.arrowDown when reading => 50.0,
      LogicalKeyboardKey.home when !typing => double.negativeInfinity,
      LogicalKeyboardKey.end when !typing => p.maxScrollExtent - p.pixels,
      _ => null,
    };
    if (delta == null) return KeyEventResult.ignored;
    if (delta == double.negativeInfinity) {
      _toStart();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.end && _farFromEnd) {
      _restartNearEnd();
      return KeyEventResult.handled;
    }
    p.pointerScroll(delta);
    // 总高度是估出来的：排出新的行以后底可能又往下挪，再补几次，停在真正的最后一行
    if (event.logicalKey == LogicalKeyboardKey.end) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _followToEnd(asked: true));
    } else if (delta > 0) {
      // 往下翻一页也可能正好到底：那时底是在排版里定下来的，不经过 [_onScroll]，在这里看一次到没到
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _scroll.hasClients && _atEnd(_scroll.position)) _follow = true;
      });
    }
    return KeyEventResult.handled;
  }

  void _focusSearch() {
    if (mounted && _searchFocus.context != null) _searchFocus.requestFocus();
  }

  @override
  void dispose() {
    logSearchRequest.removeListener(_focusSearch);
    _scroll.dispose();
    _search.dispose();
    _searchFocus.dispose();
    _pageFocus.dispose();
    _listFocus.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    logSearchRequest.addListener(_focusSearch);
    _scroll.addListener(_onScroll);
    // 页面经 ResponsiveLayout 的 LayoutBuilder 在 layout 阶段挂载，
    // 此时同步修改 provider 会触发 Riverpod "building 时修改" 断言，
    // 故延迟到第一帧渲染完成后再开始监听
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // 常驻的那一份（桌面）由连接状态带着开始收；这里再开会把用户按下的暂停取消掉。
      // 还没连上也先订阅着：平板停在这一页点了连接，从第一行起就收得到
      final cubit = context.read<LogCubit>();
      if (!cubit.resident && !cubit.state.isListening) cubit.beginListening();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final showing = TickerMode.valuesOf(context).enabled;
    if (showing == _showing) return;
    _showing = showing;
    // 平板上离开以后这一页还在树里：看不见就不收
    final cubit = context.read<LogCubit>();
    if (!cubit.resident) cubit.setVisible(showing);
    if (!showing || !isDesktopPlatform) return;
    // 换到这一页：焦点放过来。等这一帧排完，那时主框架才让这一页接焦点
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_pageFocus.hasFocus) _pageFocus.requestFocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    // 每来一批日志只有列表跟着重建；标题栏只看「有没有日志」「是不是在接收」
    // 级别全关掉时行还在：清空、搜索照旧在，看的是收下的行，不是显示出来的行
    final hasLogs = context.select<LogCubit, bool>((c) => c.state.logs.isNotEmpty);
    final listening = context.select<LogCubit, bool>((c) => c.state.isListening);
    // 仅 proxyState 变化重建；clientStatus 高频流量更新不触发日志页重建
    final running =
        context.select<VpnBloc, ProxyState>((bloc) => bloc.state.proxyState)
        is ProxyStarted;
    final appColors = Theme.of(context).extension<AppColors>()!;
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final cubit = context.read<LogCubit>();
    // 去了别的页时这一页留在树里：看不见就不跟着每一行日志重建，回来时一次补上
    final showing = TickerMode.valuesOf(context).enabled;
    // 在桌面主框架里它是并排的一页：没有返回键，底色由框架画
    final inShell = DesktopShellScope.has(context);
    // 搜索、复制全部、每行的时间：鼠标操作的平台才有
    final desk = isDesktopPlatform;
    final body = Scaffold(
      backgroundColor: inShell ? Colors.transparent : null,
      body: MobileContent(wide: true, child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                14 - PageTitle.edgeInset,
                12,
                14 - PageTitle.edgeInset,
                // 鼠标操作的平台：搜索框和节点页的在同一条线上，换页时不上下跳
                desk ? 2 : 6,
              ),
              child: PageTitle(
                title: l10n.logs,
                leading: inShell
                    ? null
                    : RoundIconButton(
                        icon: CsIcons.arrowBack,
                        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                actions: [
                  // 复制现在列出来的这些行（搜索、级别筛过以后的）。只在鼠标操作的平台
                  if (desk && hasLogs)
                    Capsule(
                      key: const ValueKey('logs-copy-all'),
                      size: CapsuleSize.header,
                      grow: false,
                      color: tone.card,
                      semanticLabel: l10n.copyAll,
                      onTap: () {
                        final rows = filterLogs(cubit.visibleOf(_rows), _query);
                        // 筛完一行都没有：不往剪贴板里写空的，也不说「已复制」
                        if (rows.isEmpty) return;
                        copyText(context, logsAsText(rows));
                      },
                      child: CapsuleLabel(l10n.copyAll, size: CapsuleSize.header, color: tone.ink),
                    ),
                  if (hasLogs)
                    RoundIconButton(
                      icon: CsIcons.deleteSweep,
                      tooltip: l10n.clearLogs,
                      onTap: () {
                        cubit.clearLogs();
                        // 清空以后搜索框不在了：搜索词也清掉，不然新来的日志被一个看不见的条件筛着
                        if (_query.isNotEmpty) {
                          _search.clear();
                          setState(() => _query = '');
                        }
                      },
                    ),
                  RoundIconButton(
                    icon: CsIcons.filterList,
                    tooltip: l10n.logLevel,
                    onTap: () => _showLevelFilter(context),
                  ),
                  // 暂停 / 继续接收日志。没连接时没有日志可收，不显示。在接收时和旁边几颗一个样子
                  // （在接收是平常的状态），暂停了才用深蓝，提醒还停着。鼠标操作的平台上图标用实心的：
                  // 线框的两条在 1 倍屏上看着像「00」
                  if (running)
                    RoundIconButton(
                      icon: switch ((listening, desk)) {
                        (true, true) => CsIconsFilled.pause,
                        (false, true) => CsIconsFilled.playArrow,
                        (true, false) => CsIcons.pause,
                        (false, false) => CsIcons.playArrow,
                      },
                      tooltip: listening ? l10n.pauseLogs : l10n.resumeLogs,
                      primary: !listening,
                      onTap: listening ? cubit.pauseListening : cubit.beginListening,
                    ),
                ],
              ),
            ),
            if (desk && hasLogs)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                child: Row(
                  children: [
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: SearchBox(
                          key: const ValueKey('logs-search'),
                          controller: _search,
                          focusNode: _searchFocus,
                          hint: l10n.searchLogs,
                          dense: isDesktopPlatform,
                          onArrowDown: _pageFocus.requestFocus,
                          onChanged: (v) {
                            _keepReading();
                            setState(() => _query = v);
                          },
                        ),
                      ),
                    ),
                    // 暂停着：只有右上角的图标换了样子，这里用字再说一句
                    if (running && !listening) ...[
                      const SizedBox(width: 12),
                      Text(l10n.logsPausedNote, style: TextStyle(fontSize: 12, color: tone.mut)),
                    ],
                  ],
                ),
              ),
            Expanded(
              child: IndexedStack(
                // 断开以后上一次的日志还在：留着给人看（连不上的原因就在里面），没有日志才写没连接
                index: running || hasLogs ? 1 : 0,
                children: [
                  if (desk)
                    const _NoLogsUntilConnected()
                  else
                    Center(
                      child: Text(
                        l10n.serviceNotRunning,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: tone.mut),
                      ),
                    ),
                  BlocConsumer<LogCubit, LogState>(
                    listenWhen: (before, now) => showing && !mapEquals(before.levelFilters, now.levelFilters),
                    listener: (_, _) => _keepReading(),
                    buildWhen: (_, _) => showing,
                    // 看不见的时候跳过了几次：不用传进来的那一份，读现在的
                    builder: (context, _) => _buildLogList(context, appColors, cubit.state),
                  ),
                ],
              ),
            ),
          ],
        ),
      )),
    );
    // 不报给读屏：报的话整页读成一个能聚焦的东西
    final page = desk ? Focus(focusNode: _pageFocus, includeSemantics: false, child: body) : body;
    // 整窗的日志页（窗口窄的时候从设置进来的）：主框架被它盖着，听不到键。这一页自己接 Ctrl+F
    if (inShell || !isDesktopPlatform) return page;
    return DesktopShortcuts(
      onCommand: (command) {
        if (command == DesktopCommand.search) _focusSearch();
      },
      child: page,
    );
  }

  /// 选要看哪些级别的日志：一块面板（见 showPanelSheet），每个级别一块，选中是深蓝；可以连着点几个。
  void _showLevelFilter(BuildContext context) {
    // 在页面上下文捕获 Cubit：面板位于 overlay，无法读取页面级 BlocProvider
    final logCubit = context.read<LogCubit>();
    showPanelSheet<void>(
      context,
      label: S.of(context).logLevel,
      builder: (sheetContext) {
        final tone = AppTone.of(sheetContext);
        return SafeArea(
          child: Padding(
            padding: isDesktopPlatform
                ? const EdgeInsets.fromLTRB(DesktopLook.dialogInset, 0, DesktopLook.dialogInset, DesktopLook.dialogInset)
                : const EdgeInsets.fromLTRB(14, 0, 14, 16),
            child: BlocBuilder<LogCubit, LogState>(
              bloc: logCubit,
              builder: (context, state) {
                final levels = state.levelFilters.keys.toList();
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: isDesktopPlatform
                          ? const EdgeInsets.only(bottom: 14)
                          : const EdgeInsets.fromLTRB(6, 0, 6, 10),
                      // 面板的标题：读屏按标题报
                      child: Semantics(
                        header: true,
                        child: Text(
                          S.of(context).logLevel,
                          style: isDesktopPlatform
                              ? DesktopLook.dialogTitle(tone)
                              : TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: tone.ink),
                        ),
                      ),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        child: TileColumn(
                          children: [
                            for (final level in levels)
                              (radius) {
                                // 面板点了不关：新的样子从手指落下的地方铺开，底色和字一起换
                                return SelectionReveal(
                                  key: ValueKey(level),
                                  selected: state.levelFilters[level] ?? false,
                                  builder: (context, on) => Tile(
                                  radius: radius,
                                  // 鼠标操作的平台：可以多选的清单，选中的打勾，不把整行涂成深蓝
                                  color: on && !isDesktopPlatform ? tone.sel : tone.card,
                                  selected: on,
                                  minHeight: 48,
                                  // 切换后不关闭面板，过滤立即生效；点面板外面关闭
                                  onTap: () => logCubit.onFilterChanged(level, !on),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          logLevelLabel(S.of(context), level),
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: isDesktopPlatform ? (on ? FontWeight.w700 : AppType.medium) : FontWeight.w700,
                                            color: on && !isDesktopPlatform ? tone.onSel : tone.ink,
                                          ),
                                        ),
                                      ),
                                      if (on) Icon(CsIcons.check, size: 20, color: isDesktopPlatform ? tone.sel : tone.onSel),
                                    ],
                                  ),
                                  ),
                                );
                              },
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }

  Widget _buildLogList(BuildContext context, AppColors appColors, LogState logState) {
    _updateRows(logState.logs);
    // 级别筛选只管看得到哪些行：关掉的级别不显示，行还留着
    final visible = context.read<LogCubit>().visibleOf(_rows);
    // 还没有日志：写一句说明，不留一整页空白。列表没了，之后来的行从最新一行开始跟
    if (logState.logs.isEmpty) {
      _follow = true;
      _selecting = false;
      // 鼠标操作的平台上暂停着（列表只在连着的时候出来）：写已经暂停、怎么继续，不写「还没有日志」
      final paused = isDesktopPlatform && !logState.isListening;
      return _EmptyLogs(paused ? S.of(context).logsPausedEmpty : S.of(context).noLogsYet);
    }
    final logs = filterLogs(visible, _query);
    // 搜索没有结果：说一句，不留一整页空白。同上，回到跟着最新一行
    if (logs.isEmpty) {
      _follow = true;
      _selecting = false;
      return Align(
        alignment: const Alignment(0, -0.3),
        child: Text(
          S.of(context).noMatchingLogs,
          style: TextStyle(fontSize: 13, color: AppTone.of(context).mut),
        ),
      );
    }
    final anchor = _anchorIn(logs);
    // 鼠标操作的平台上，一行的字和别的页对齐
    final side = isDesktopPlatform ? DesktopLook.textEdge : 20.0;
    // 列表按新的行排好以后，停在最底下的接着到最底下
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _toEnd = false;
      _followToEnd();
      _fillEnd(logs);
    });
    return SelectionArea(
      focusNode: _listFocus,
      onSelectionChanged: _onSelectionChanged,
      contextMenuBuilder: (context, region) =>
          buildTextMenu(context, region.contextMenuAnchors, region.contextMenuButtonItems),
      child: CustomScrollView(
        key: const ValueKey('logs-list'),
        controller: _scroll,
        physics: _physics,
        center: _rowsFrom,
        semanticChildCount: logs.length,
        slivers: [
          if (anchor > 0) SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 4, side, 0),
            sliver: SliverList.builder(
              // 换了分界就重新排：留着的话，框架按原来记的位置接着排，行重新折行以后两边对不上
              key: ObjectKey(logs[anchor]),
              itemCount: anchor,
              addSemanticIndexes: false,
              itemBuilder: (context, index) => _indexed(
                logs,
                anchor - 1 - index,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [_buildRow(context, appColors, logs[anchor - 1 - index]), _buildLine(context)],
                ),
              ),
            ),
          ),
          SliverPadding(
            key: _rowsFrom,
            // 最后一行不落在系统导航键下面
            padding: EdgeInsets.fromLTRB(side, anchor == 0 ? 4 : 0, side, 24 + MediaQuery.paddingOf(context).bottom),
            sliver: SliverList.separated(
              key: ObjectKey(logs[anchor]),
              itemCount: logs.length - anchor,
              addSemanticIndexes: false,
              separatorBuilder: (context, _) => _buildLine(context),
              itemBuilder: (context, index) =>
                  _indexed(logs, anchor + index, _buildRow(context, appColors, logs[anchor + index])),
            ),
          ),
        ],
      ),
    );
  }

  static const _rowsFrom = ValueKey('logs-from');

  /// 读屏报「第几行」用的序号：在整份列表里数。框架自己数的话，两段各从 0 开始，前面一段还是倒着的。
  Widget _indexed(List<SingBoxLog> logs, int at, Widget child) =>
      IndexedSemantics(key: ObjectKey(logs[at]), index: at, child: child);

  /// 日志是读数：一条一段，中间一条细线，没有底色。鼠标操作的平台上行距收紧：一屏多看几行。
  Widget _buildLine(BuildContext context) =>
      Divider(height: isDesktopPlatform ? 9 : 13, thickness: 1, color: AppTone.of(context).track);

  Widget _buildRow(BuildContext context, AppColors appColors, SingBoxLog singBoxLog) {
    final levelColor = switch (singBoxLog.level) {
      LogLevel.trace => Theme.of(context).colorScheme.onSurface,
      LogLevel.debug => appColors.logDebug,
      LogLevel.info => appColors.logInfo,
      LogLevel.warn => appColors.logWarn,
      LogLevel.error || LogLevel.fatal || LogLevel.panic => appColors.logError,
      _ => null,
    };
    return Text.rich(
      // 分界换了以后同一个位置是另一行：连同选着的状态一起换掉，不留在原处改字
      key: ObjectKey(singBoxLog),
      TextSpan(
        style: const TextStyle(fontSize: 12, height: 1.45),
        children: [
          // 收到这一行的时间：认出「刚才那一次」靠它。等宽数字，上下行对齐
          if (isDesktopPlatform && singBoxLog.time != null)
            TextSpan(
              text: '${logTimeLabel(singBoxLog.time)}  ',
              style: TextStyle(
                color: AppTone.of(context).mut,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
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
  }
}

/// 没有日志时的一句话。鼠标操作的平台上和别的页的空状态一个样子：上面一只小猫。
class _EmptyLogs extends StatelessWidget {
  const _EmptyLogs(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final line = Text(text, style: TextStyle(fontSize: 13, color: AppTone.of(context).mut));
    return Align(
      alignment: const Alignment(0, -0.3),
      child: isDesktopPlatform
          ? Column(mainAxisSize: MainAxisSize.min, children: [const EmptyMark(), const SizedBox(height: 16), line])
          : line,
    );
  }
}

/// 桌面上没连着、也没有上一次的日志。正在连、正在断开时和侧栏写一样的词，别的时候写怎么才有日志。
class _NoLogsUntilConnected extends StatelessWidget {
  const _NoLogsUntilConnected();

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    final proxyState = context.select<VpnBloc, ProxyState>((bloc) => bloc.state.proxyState);
    return ValueListenableBuilder(
      valueListenable: connectPreparing,
      builder: (context, _, _) => _EmptyLogs(switch (withPreparing(connectionPhaseOf(proxyState, hasError: false))) {
        ConnectionPhase.connecting => l10n.connecting,
        ConnectionPhase.disconnecting => l10n.a11yDisconnecting,
        _ => l10n.connectToSeeLogs,
      }),
    );
  }
}
