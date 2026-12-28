import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/main.dart' show navigatorKey;
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/frame_front.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/log/log_page.dart';
import 'package:clash_sing_app/src/ui/log/mobile/log_page_mobile.dart' show logSearchRequest;
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_status.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/main_page_mobile.dart';
import 'package:clash_sing_app/src/ui/main/mobile/phase_announcer.dart';
import 'package:clash_sing_app/src/ui/main/mobile/wash_background.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart' show homeTestRequest, proxiesSearchRequest, proxiesTestRequest;
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 带侧栏的主框架：左边是侧栏（见 [DesktopSidebar]），右边是页面。横屏的平板和鼠标操作的平台用它；
/// 鼠标操作的平台上窗口再窄也是它，窄于 [desktopBreakpoint] 时侧栏只剩图标。
///
/// 页面用的是和手机同一批；差别在框架：导航从底部栏换成侧栏，电源键跟着进了侧栏，
/// 所以每一页都在。页面底色由这里统一画（连上时品牌色从电源键铺开，盖满整窗，
/// 侧栏一起换色）。日志在这里是并排的一页，不是盖住整窗的二级页面：看着日志也能重连。
/// 原生菜单栏「Settings… (⌘,)」触发切到设置页的信号（值递增即触发）。
final ValueNotifier<int> desktopSettingsRequest = ValueNotifier<int>(0);

/// 原生菜单栏「文件 → 添加订阅… (⌘N)」触发打开添加订阅的信号（值递增即触发）。
final ValueNotifier<int> desktopAddSubscriptionRequest = ValueNotifier<int>(0);

/// 托盘菜单「选节点」触发切到节点页的信号（值递增即触发）。
final ValueNotifier<int> desktopProxiesRequest = ValueNotifier<int>(0);

class MainPageDesktop extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  const MainPageDesktop({required this.navigationShell, super.key});

  /// 触控的平台上单列的页面最宽这么多，靠着侧栏排（见 [shellColumnMaxWidth]）。
  /// 页面区够宽时主页、订阅、设置排两栏、规则铺满，不受它限制（见 [shellTwoPaneMin]）。
  static const double contentMaxWidth = shellColumnMaxWidth;

  /// 触控的平台上屏幕矮于这么多（横放的手机）时侧栏只剩图标；主页也从这个高度起才排两栏（见 [homeShellLayoutOf]）。
  static const double touchRailBelow = 480;

  /// 节点页在第几个分支：它是多列的格子，用满宽度。
  static const int proxiesBranch = 1;

  /// 主页是导航里的第几页。
  static const int homeBranch = 0;

  @override
  State<MainPageDesktop> createState() => _MainPageDesktopState();
}

class _MainPageDesktopState extends State<MainPageDesktop> {
  /// 现在看的是日志。
  bool _logs = false;

  /// 日志页建过没有：第一次打开才建，之后留着（搜索词、滚到哪里不丢）。
  bool _logsBuilt = false;

  /// 平板的日志：和日志页一起建。由这里拿着，侧栏才知道有没有日志可看。鼠标操作的平台用应用拿着的
  /// 那一份（见 DesktopLog），这里是 null。
  LogCubit? _logCubit;

  StatefulNavigationShell get _shell => widget.navigationShell;

  @override
  void initState() {
    super.initState();
    connectPreparing.addListener(_onPreparing);
    desktopSettingsRequest.addListener(_onOpenSettingsRequest);
    desktopAddSubscriptionRequest.addListener(_onAddSubscriptionRequest);
    desktopProxiesRequest.addListener(_onOpenProxiesRequest);
  }

  @override
  void dispose() {
    connectPreparing.removeListener(_onPreparing);
    desktopSettingsRequest.removeListener(_onOpenSettingsRequest);
    desktopAddSubscriptionRequest.removeListener(_onAddSubscriptionRequest);
    desktopProxiesRequest.removeListener(_onOpenProxiesRequest);
    unawaited(_logCubit?.close());
    super.dispose();
  }

  Future<void> _onOpenSettingsRequest() => _openFromOutside(DesktopCommand.settings);

  Future<void> _onOpenProxiesRequest() => _openFromOutside(DesktopCommand.proxies);

  Future<void> _onAddSubscriptionRequest() async {
    // 已经在添加订阅：留着，填了一半的不丢
    if (GoRouter.of(context).state.matchedLocation == AppRouter.editSub) return;
    if (await _uncover() && mounted) await context.push(AppRouter.editSub);
  }

  Future<void> _openFromOutside(DesktopCommand page) async {
    if (await _uncover()) _go(page.branch!);
  }

  /// 响应窗口外面的菜单（原生菜单栏、托盘）之前：一层一层关掉上面盖着的页或弹框，都关掉了返回 true。
  /// 用 maybePop：没保存的表单会先问「放弃修改？」。选「放弃」接着关，选「继续编辑」留在原处。
  Future<bool> _uncover() async {
    final navigator = navigatorKey.currentState;
    while (navigator != null && navigator.canPop()) {
      final top = _topRoute(navigator);
      await navigator.maybePop();
      // 不让关的页也会让 maybePop 返回 true，所以看它还在不在
      if (!top.isActive) continue;
      final question = _topRoute(navigator);
      if (question == top) return false;
      await question.popped;
      // 答案先回到表单那边，由它决定关不关自己
      await Future<void>.delayed(Duration.zero);
      if (top.isActive) return false;
    }
    return mounted;
  }

  /// 最上面的路由。谓词第一次就返回 true，不关任何东西。
  static Route<dynamic> _topRoute(NavigatorState navigator) {
    late Route<dynamic> top;
    navigator.popUntil((route) {
      top = route;
      return true;
    });
    return top;
  }

  /// 连接请求被接受或者收掉了：侧栏的状态和开关跟着重画。
  void _onPreparing() {
    if (mounted) setState(() {});
  }

  void _showLogs() => setState(() {
    _logs = true;
    _logsBuilt = true;
    // 已经有了就按设置重算一次级别：离开以后可能在设置里改过
    if (!isDesktopPlatform) (_logCubit ??= LogCubit()).refreshLevels();
  });

  void _go(int branch) {
    final same = !_logs && branch == _shell.currentIndex;
    if (_logs) setState(() => _logs = false);
    // 点当前这一项回到这一页的起点
    _shell.goBranch(branch, initialLocation: same);
  }

  @override
  Widget build(BuildContext context) {
    final proxyState = context.select<VpnBloc, ProxyState>((b) => b.state.proxyState);
    final failure = context.select<VpnBloc, VpnErrorKind?>((b) => b.state.failure);
    // 「没有订阅」只在内核停着时才算数：连着的时候订阅没了，仍然能断开
    final hasSubscription = powerOperable(
      profileId: context.select<ProfileCubit, int>((c) => c.state.profileId),
      state: proxyState,
    );
    final phase = hasSubscription
        ? withPreparing(connectionPhaseOf(proxyState, hasError: failure != null))
        : ConnectionPhase.idle;
    final direct = isDirectMode(context.select<VpnBloc, String?>((b) => b.state.clashMode?.currentMode));
    final index = _shell.currentIndex;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final width = MediaQuery.sizeOf(context).width;
    // 底色从电源键铺开：WashBackground 要的是电源键中心离右边、下边的距离。
    // 鼠标操作的平台上那里是连接开关，位置不同
    // 触控的平台看高度：横放的手机上带字的侧栏只露得出两三项
    final rail = isDesktopPlatform
        ? width < desktopBreakpoint
        : MediaQuery.sizeOf(context).height < MainPageDesktop.touchRailBelow;
    final center = rail
        ? (isDesktopPlatform ? DesktopSidebar.railSwitchCenter : DesktopSidebar.railPowerCenter)
        : isDesktopPlatform
        ? DesktopSidebar.switchCenter
        : DesktopSidebar.powerCenter;
    final pad = MediaQuery.paddingOf(context);
    final fromStart = center.dx + (rtl ? pad.right : pad.left);
    // 底部和侧栏一样用 viewPadding：弹出键盘时电源键不动，起点也不动
    final origin = Offset(rtl ? fromStart : width - fromStart, center.dy + MediaQuery.viewPaddingOf(context).bottom);

    void power() {
      if (!hasSubscription) {
        context.push(AppRouter.editSub);
      } else if (phase == ConnectionPhase.connected) {
        requestDisconnect(context);
      } else if (phase == ConnectionPhase.connecting && isDesktopPlatform) {
        // 连接中再点一次：取消这一次连接。触控的平台不给（那里内核在连接中不接停止的请求）
        requestCancelConnect(context);
      } else if (phase == ConnectionPhase.idle || phase == ConnectionPhase.failed) {
        requestConnect(context);
      }
    }

    void run(DesktopCommand command) {
      final branch = command.branch;
      if (branch != null) return _go(branch);
      switch (command) {
        case DesktopCommand.addSubscription:
          context.push(AppRouter.editSub);
        case DesktopCommand.openLogs:
          _showLogs();
        case DesktopCommand.togglePower:
          power();
        case DesktopCommand.search:
          // 在日志页找的是日志；别的页找的是节点
          if (_logs) {
            logSearchRequest.value++;
          } else if (index == MainPageDesktop.proxiesBranch) {
            proxiesSearchRequest.value++;
          } else {
            // 先换到节点页，等它排完这一帧，搜索框才在
            _go(MainPageDesktop.proxiesBranch);
            WidgetsBinding.instance.addPostFrameCallback((_) => proxiesSearchRequest.value++);
            WidgetsBinding.instance.ensureVisualUpdate();
          }
        case DesktopCommand.testLatency:
          (index == MainPageDesktop.homeBranch ? homeTestRequest : proxiesTestRequest).value++;
        default:
          break;
      }
    }

    final status = _SidebarStatus(
      phase: phase,
      failure: failure,
      onLogs: _showLogs,
      logs: _logCubit,
      rail: rail,
      // 没有选中的订阅时主页不画状态带（连着的时候订阅被删了）：这一块照常写
      onHome:
          !_logs &&
          index == MainPageDesktop.homeBranch &&
          context.select<ProfileCubit, int>((c) => c.state.profileId) > 0,
    );

    // 横屏的手机和平板也走这个框架：日志不算主页，返回键先回主页
    return BackToHome(
      atHome: !_logs && index == MainPageDesktop.homeBranch,
      goHome: () => _go(MainPageDesktop.homeBranch),
      // 阶段变了给读屏播报一次：在哪一页按的电源键都听得到
      child: PhaseAnnouncer(
      phase: phase,
      direct: direct,
      child: DesktopShortcuts(
        onCommand: run,
        // 测延迟只在看得到结果的页上：节点页，和连着时列着节点的主页
        unavailable: {
          if (_logs ||
              !(index == MainPageDesktop.proxiesBranch ||
                  index == MainPageDesktop.homeBranch && phase == ConnectionPhase.connected && !direct))
            DesktopCommand.testLatency,
          // 正在断开：等它停完
          if (phase == ConnectionPhase.disconnecting) DesktopCommand.togglePower,
        },
        child: _ShellScaffold(
          child: WashBackground(
            phase: phase,
            origin: origin,
            sidebar: rail ? DesktopSidebar.railWidth : DesktopSidebar.width,
            child: Row(
              children: [
                // 侧栏自己一层：换页、电源键转圈时只重画它
                RepaintBoundary(
                  child: DesktopSidebar(
                    rail: rail,
                    index: index,
                    onDestination: _go,
                    phase: phase,
                    hasSubscription: hasSubscription,
                    onPower: power,
                    onLogs: _showLogs,
                    logsSelected: _logs,
                    direct: direct,
                    status: status,
                  ),
                ),
                Expanded(
                  // 靠侧栏的那一边，侧栏已经让开了系统栏和挖孔：页面不再让一次
                  child: MediaQuery.removePadding(
                    context: context,
                    removeLeft: !rtl,
                    removeRight: rtl,
                    child: DesktopShellScope(
                    openLogs: _showLogs,
                    child: _Sheet(
                      child: LayoutBuilder(
                      builder: (context, area) => Align(
                      alignment: AlignmentDirectional.topStart,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          // 鼠标操作的平台上每一页都拿到整个页面区，多宽由页面自己限（表格、设置各不相同，
                          // 滚动条要在窗口边上）。触控的平台上页面区放得下两栏时也一样，排单列的页自己限：
                          // 按页换宽度的话，盖住的那几页也跟着重排，主页会丢掉两栏的版式
                          maxWidth:
                              _logs ||
                                  isDesktopPlatform ||
                                  index == MainPageDesktop.proxiesBranch ||
                                  area.maxWidth >= shellTwoPaneMin
                              ? double.infinity
                              : MainPageDesktop.contentMaxWidth,
                        ),
                        // 两份都留在树里：从日志回来，原来那一页的滚动位置、展开的状态都在
                        child: _RailFailure(
                          status: rail && !isDesktopPlatform && phase == ConnectionPhase.failed ? status : null,
                          child: IndexedStack(
                          index: _logs ? 1 : 0,
                          sizing: StackFit.expand,
                          children: [
                            // 被盖住的那一页留在树里（滚动位置、展开的状态都在），但不接键盘焦点；
                            // 动画也停下（IndexedStack 只是不画它，不停 Ticker，例如主页的网速曲线）
                            TickerMode(
                              enabled: !_logs,
                              child: ExcludeFocus(excluding: _logs, child: TabFade(index: index, child: _shell)),
                            ),
                            if (_logsBuilt)
                              TickerMode(
                                enabled: _logs,
                                child: ExcludeFocus(excluding: !_logs, child: LogPage(cubit: _logCubit)),
                              )
                            else
                              const SizedBox.shrink(),
                          ],
                        ),
                        ),
                      ),
                      ),
                    ),
                    ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// 主框架的 Scaffold。键盘弹出时提示条要让到键盘上面，所以它照常让开键盘；里面的 [child] 仍按
/// 整个窗口的高度排，并且照样拿得到键盘的高度：侧栏不变矮（不然导航项被挤到只剩几项），
/// 每一页由自己的 Scaffold 让。
class _ShellScaffold extends StatelessWidget {
  const _ShellScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: LayoutBuilder(
        builder: (context, box) {
          final height = box.maxHeight + media.viewInsets.bottom;
          return OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: height,
            maxHeight: height,
            child: MediaQuery(data: media, child: child),
          );
        },
      ),
    );
  }
}

/// 触控的窄侧栏里没有地方写为什么没连上：写在页面下面，一直留到下一次连接。
class _RailFailure extends StatelessWidget {
  const _RailFailure({required this.status, required this.child});

  final Widget? status;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final status = this.status;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: MediaQuery.removePadding(context: context, removeBottom: status != null, child: child),
        ),
        if (status != null)
          Padding(
            padding: EdgeInsets.fromLTRB(20, 6, 20 + MediaQuery.paddingOf(context).right, 6 + MediaQuery.viewPaddingOf(context).bottom),
            child: status,
          ),
      ],
    );
  }
}

/// 侧栏里电源键上面那几行读数：从各个状态里取数，交给 [DesktopStatus] 写出来。
/// 网速每秒变一次：只有它自己重建。
class _SidebarStatus extends StatelessWidget {
  const _SidebarStatus({
    required this.phase,
    required this.failure,
    required this.onLogs,
    required this.logs,
    required this.onHome,
    required this.rail,
  });

  /// 侧栏只剩图标。触控的平台上这时状态词就在旁边写着「连接失败」：说不出原因就写怎么办。
  final bool rail;

  /// 现在是不是在主页。鼠标操作的平台的主页自己都有：这一块不重复写。
  final bool onHome;

  final ConnectionPhase phase;
  final VpnErrorKind? failure;
  final VoidCallback onLogs;

  /// 平板的日志；还没打开过日志页时为 null。鼠标操作的平台不看它。
  final LogCubit? logs;

  @override
  Widget build(BuildContext context) {
    // 过渡只给鼠标操作的平台；平板走这个框架时这一块直接换
    if (!isDesktopPlatform) return _content(context);
    // 这一块是哪一种：种类换了才做过渡（长出来、收回去、换成另一种），内容在变时不做
    final kind = onHome
        ? 'none'
        : phase == ConnectionPhase.failed
        ? 'failed'
        : phase == ConnectionPhase.connected
        ? 'on'
        : 'none';
    return StatusReveal(kind: kind, empty: kind == 'none', child: _content(context));
  }

  Widget _content(BuildContext context) {
    // 鼠标操作的平台的主页上不写：连着时的节点、模式、网速，没连上的原因和「看日志」，页面里都有
    if (onHome && isDesktopPlatform) return const SizedBox.shrink();
    if (phase == ConnectionPhase.failed) {
      Widget status(VoidCallback? onLogs) => ValueListenableBuilder<String?>(
        valueListenable: DesktopLog.failureReason,
        builder: (context, reason, _) =>
            DesktopStatus(
              failure: failure ?? VpnErrorKind.other,
              reason: reason,
              noReason: rail && !isDesktopPlatform ? S.of(context).retryHint : null,
              onLogs: onLogs,
            ),
      );
      if (isDesktopPlatform) return status(onLogs);
      // 平板上日志页打开过才收日志：一行都没有时点进去是空的，不放「看日志」
      final logs = this.logs;
      if (logs == null) return status(null);
      return BlocSelector<LogCubit, LogState, bool>(
        bloc: logs,
        selector: (state) => state.logs.isNotEmpty,
        builder: (context, hasLogs) => status(hasLogs ? onLogs : null),
      );
    }
    if (phase != ConnectionPhase.connected) return const SizedBox.shrink();
    final l10n = S.of(context);
    final node = context.select<HomeProxiesCubit, String?>((c) => c.state.selectedGroupItem?.tag);
    final mode = context.select<VpnBloc, String?>((b) => b.state.clashMode?.currentMode);
    return BlocSelector<VpnBloc, VpnState, (String, String)?>(
      selector: (state) {
        final status = state.clientStatus;
        // 新连接等它自己的第一条流量状态（见 LiveTraffic）
        // 只在鼠标操作的平台看这个标记：平板走这个框架时没有报它的那个绑定，照原样显示
        final traffic = (!isDesktopPlatform || LiveTraffic.fresh.value) && status != null && status.trafficAvailable;
        // 两个数用同一个单位：「3.2 MB/s」旁边写「0.2 MB/s」，一眼比得出大小
        return traffic ? pairSpeedLabels(down: status.downlink, up: status.uplink) : null;
      },
      builder: (context, speeds) => DesktopStatus(
        node: node,
        mode: mode == null ? null : clashModeLabel(l10n, mode),
        uplink: speeds?.$2,
        downlink: speeds?.$1,
      ),
    );
  }
}

/// 鼠标操作的平台上，页面内容放在窗口外框上面的一张面上。
///
/// 窗口的底色跟着连接状态换（那是「连没连上」的信号），侧栏直接在它上面；内容在这张面上，
/// 颜色稳一些，字和细线都更清楚：浅色主题一直接近白，深色主题跟着状态微微变。触控的平台
/// （平板走这个框架时）没有这张面。
///
/// 面是窗口的一部分，不是浮在窗口上的卡片：右边、下边贴住窗口，只有靠侧栏的上角是圆的
/// （从侧栏和顶条里切出来的那一角）。窗口自己的圆角由系统裁。macOS 全屏时顶条收起，
/// 上边也贴住屏幕：没有圆角，也没有细线。
class _Sheet extends StatelessWidget {
  const _Sheet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!isDesktopPlatform) return child;
    final tone = AppTone.of(context);
    // 顶条收起了：上边贴住屏幕
    final flush = WindowCaptionBar.collapsedOf(context);
    final line = DesktopLook.sheetLine(tone);
    // 只剩一条边时要给空：给零圆角的话 Flutter 不画
    final radius = flush
        ? null
        : const BorderRadiusDirectional.only(topStart: Radius.circular(DesktopLook.sheetRadius));
    return Padding(
      // 上面是窗口的顶条（WindowCaptionBar，包在应用最外层）时已经隔开了：上面不再留
      padding: EdgeInsets.only(top: ownsTitleBar(defaultTargetPlatform) ? 0 : 10),
      child: ClipRRect(
        borderRadius: radius ?? BorderRadius.zero,
        child: DecoratedBox(
          // 细线画在内容的上面，不占地方；贴着窗口的右边和下边没有
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: radius,
            border: BorderDirectional(top: flush ? BorderSide.none : line, start: line),
          ),
          child: CustomPaint(
            painter: _SheetGround(
              FrameFront.maybeOf(context),
              Theme.of(context).brightness,
              DesktopLook.sheet(tone, Theme.of(context).brightness),
            ),
            // 换底色的那半秒里只重画底色，不重画整页内容
            child: RepaintBoundary(child: child),
          ),
        ),
      ),
    );
  }
}

/// 内容面的底色。深色主题里跟着外框的前沿从没连上的换到连上的；浅色主题的两种几乎一样，用主题上的 [color]。
class _SheetGround extends CustomPainter {
  _SheetGround(this.front, this.brightness, this.color)
    : super(repaint: brightness == Brightness.dark ? front : null);

  final FrameFront? front;
  final Brightness brightness;
  final Color color;

  Color _of({required bool connected}) =>
      DesktopLook.sheet(AppTone.resolve(brightness, connected: connected, desktop: true), brightness);

  @override
  void paint(Canvas canvas, Size size) {
    final front = this.front;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = front == null || brightness == Brightness.light
            ? color
            : Color.lerp(_of(connected: false), _of(connected: true), front.pane)!,
    );
  }

  @override
  bool shouldRepaint(_SheetGround old) =>
      front != old.front || brightness != old.brightness || color != old.color;
}
