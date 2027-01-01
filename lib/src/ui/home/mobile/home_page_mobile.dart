import 'dart:async';
import 'dart:math' as math;

import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:clash_sing_app/src/ui/widgets/pixel_border.dart';
import 'package:clash_sing_app/src/ui/home/service_install_dialog.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart' show DesktopCommand, desktopShortcutLabel;
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/semantics.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_status.dart';
import 'package:clash_sing_app/src/utils/node_delay_test.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_connect_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:clash_sing_app/src/blocs/windows_service/windows_service_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item.dart' show syncFromSubscriptionsPage;
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:clash_sing_app/src/ui/widgets/content_swap.dart';
import 'package:clash_sing_app/src/ui/widgets/morph_switch.dart';
import 'package:clash_sing_app/src/ui/widgets/flag_badge.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/home/mobile/status_word.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_group_picker.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_hint.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/follow_content_physics.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/steady_fit.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 本次 App 运行是否已弹过"服务未安装"提示。
///
/// top-level 可变状态：与 widget 生命周期解耦，切 tab / rebuild / 热重载都不会重弹；
/// 只有冷启动 App 才重置。属验证性临时代码。
bool _windowsServicePromptShown = false;

/// 平板（触控、带侧栏的框架）上主页的几种版式。
enum HomeShellLayout {
  /// 一整页滚动，代理组点开才展开：横过来的手机、很矮的分屏。
  page,

  /// 一列：状态在上，节点铺开在下面，用满剩下的高度。
  stacked,

  /// 两栏：左边状态，右边节点，各滚各的。
  split,
}

/// 页面区（侧栏以外）有 [size] 这么大时用哪种版式。看的是大小，不看是什么设备。
HomeShellLayout homeShellLayoutOf(Size size, {double textScale = 1}) {
  if (size.width >= shellTwoPaneMin && size.width > size.height && size.height >= 480) return HomeShellLayout.split;
  // 状态那一段在默认字号下约 400 高，字号放大时跟着长：下面至少还要放得下几行节点
  if (size.height >= 700 * math.max(1.0, textScale)) return HomeShellLayout.stacked;
  return HomeShellLayout.page;
}

/// 鼠标操作的平台：主页现在露在外面，连接失败的原因就写在上面。
///
/// `VpnErrorListener` 靠它决定连接失败时弹不弹提示条：看得见就不弹（同一件事说两遍，还盖住主页的内容）；
/// 在别的页、被顶层页面盖住、没有订阅时照弹。上面开着对话框时这里仍是 true，由 `VpnErrorListener` 自己看。
final ValueNotifier<bool> desktopHomeShowsFailure = ValueNotifier<bool>(false);

/// 主页：一屏就是整个控制台。
///
/// 从上到下是一条配置链：订阅 → 节点 → 代理组 → 出站模式。开关是每一页都有的电源键
/// （在底部栏里）。页头的两行字是读数，不能点；下面的拼块都能点，而且整块能点。
class HomePageMobile extends StatefulWidget {
  const HomePageMobile({super.key, this.nodesPane});

  /// 主页上铺开的节点列表（鼠标操作的平台和平板）。不给就是嵌入的那一份；测试里换成占位。
  final Widget? nodesPane;

  /// 现在几点。测试里换掉。
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  @override
  State<HomePageMobile> createState() => _HomePageMobileState();
}

class _HomePageMobileState extends State<HomePageMobile>
    with TickerProviderStateMixin {
  static const double _contentMaxWidth = 600;

  /// 连上以后展开的那两行（代理组、出站模式）。
  late final AnimationController _unfold = AnimationController(
    vsync: this,
    duration: Motion.unfold,
    reverseDuration: Motion.fold,
  );
  late final Animation<double> _unfoldT = CurvedAnimation(
    parent: _unfold,
    curve: const Interval(0.125, 1, curve: Motion.slide),
    // 收起用离场曲线：先慢后快，和展开的「先快后慢」对称。
    // （反向播放时进度是从 1 到 0，所以把曲线翻过来用）
    reverseCurve: Motion.depart.flipped,
  );

  bool _groupOpen = false;

  /// 代理组那一行小字里写的名字（默认的那个选择器在订阅里叫什么）。
  String? _lastGroupName;

  /// 出口 IP 胶囊上一次显示的地址（含旗帜）。
  String? _lastIpText;

  /// 主页的滚动位置。
  final _pageScroll = ScrollController();

  /// 代理组展开的列表不存滚动位置（每次展开从选中的那一项看起）。它在主页的滚动区里面，
  /// 不隔开的话会和主页用同一个键，把主页的滚动位置盖掉。
  final _groupBucket = PageStorageBucket();

  /// 桌面的两种版式里各自的主要按钮：没连接时的「连接」，连着时的「断开」。换版式时焦点从一颗交给另一颗。
  final _connectFocus = FocusNode();
  final _disconnectFocus = FocusNode();

  final _contentKey = GlobalKey();
  final _headerKey = GlobalKey();
  final _stripKey = GlobalKey();
  final _subscriptionKey = GlobalKey();
  final _nodeKey = GlobalKey();
  final _groupRowKey = GlobalKey();

  /// 平板上铺开的节点列表：转屏换版式时还是同一份（滚到哪里不丢）。
  final _nodesKey = GlobalKey();

  /// 代理组开合的进度。时长和曲线跟展开区自己的动画一样，两边同一帧起步。
  late final AnimationController _groupC = AnimationController(
    vsync: this,
    duration: Motion.open,
    reverseDuration: Motion.close,
  )..addStatusListener(_onGroupStatus);
  late final Animation<double> _groupT = CurvedAnimation(
    parent: _groupC,
    curve: Motion.slide,
    reverseCurve: Motion.slide.flipped,
  );

  /// 开合期间页面该在哪里（见 [ExpandFollow]）。
  final _groupFollow = ExpandFollow();

  late final FollowContentPhysics _pagePhysics = FollowContentPhysics(pixelsFor: _pagePixelsFor);

  /// 代理组展开后内容比屏幕高，最下面的出站模式那一排要留在底部栏上方（手指在展开区里
  /// 滑只会滚展开区自己，够不着被挤到栏后面的东西），所以页面要往上走。
  ///
  /// 做成一个连贯的动作：展开的同时页面就按同一个进度往上走，上面的内容上移、出站模式
  /// 下移，一起开始一起停；收起是它的倒放。不这样做的话是两段：先是出站模式被推到底，
  /// 然后才轮到页面动（收起时反过来），中间换手的那一下看起来是卡了。
  double? _pagePixelsFor(double maxScrollExtent) =>
      _groupFollow.active ? _groupFollow.pixelsFor(maxScrollExtent, _groupT.value) : null;

  /// 展开区这一次比最多能露出的高度矮多少。
  double _groupTrim = 0;

  /// 定下 [_groupTrim] 时列表不被裁的话有多高。
  double _groupTrimList = 0;

  /// 展开后页面要往上走一段，走到哪里停由展开区的高度决定。按最多能露出的高度算，页面可能
  /// 停在某一行的中间，最上面露出来的那一行被切掉一截。所以把展开区矮一点，让页面正好停在
  /// 一行的边上。
  ///
  /// 展开区尽量多露：组多的订阅有几十项，只露两三行要滑很久。所以页面往上让到能让的最远
  /// 一处，最远是当前节点那一块顶着上边（当前节点和代理组这一行留在屏幕里：选的就是它们）。
  double _trimFor({required double slack, required double closedMax}) {
    final content = _contentKey.currentContext?.findRenderObject();
    if (content is! RenderBox) return 0;
    final options = _groupView(context.read<HomeProxiesCubit>().state).$1;
    if (options.isEmpty) return 0;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    final item = HomeGroupPicker.itemHeight * scale;
    final list = HomeGroupPicker.listHeight(options.length, scale);
    // 展开到头时页面滚到哪里（展开区上面还有一道缝）
    final end = closedMax > 0 ? closedMax + list + Tiles.gap : list + Tiles.gap - slack;
    if (end <= 0) return 0;
    double? topOf(GlobalKey key) {
      final box = key.currentContext?.findRenderObject();
      return box is RenderBox ? box.localToGlobal(Offset.zero, ancestor: content).dy : null;
    }

    // 可以停的位置：不动；页头整行滚出去、出口那一行顶着上边；再往后是某一块顶着上边，
    // 它上面只留块与块之间的那道缝（内容上面本来有 12 的边距；留 12 的话上一行的下沿会
    // 露出一条边）：订阅块，然后是当前节点那一块（它自己带着上面的缝）
    final strip = topOf(_stripKey), subscription = topOf(_subscriptionKey), node = topOf(_nodeKey);
    final stops = <double>[
      0,
      if (strip != null) strip + 12,
      if (subscription != null) subscription + 12 - Tiles.gap,
      if (node != null) node + 12,
    ];
    stops.sort();
    // 不超过 end 的最远一处：停在那里，展开区被裁掉的最少
    final stop = stops.lastWhere((s) => s <= end + 0.5);
    final trim = end - stop;
    if (trim <= 0) return 0;
    // 裁完至少还露出两行（小屏放宽到一行半）
    for (final rowsShown in [2.0, 1.5]) {
      final least = math.min(list, item * rowsShown + Tiles.gap * (rowsShown.ceil() - 1));
      if (list - trim >= least - 0.5) return trim;
    }
    // 很矮的屏幕（横屏、矮窗口）连一行半也放不下：再让一步，代理组这一行顶着上边，
    // 列表有多少地方用多少。不能不裁：那样页面会一直滚到这一行也出了屏幕
    final row = topOf(_groupRowKey);
    if (row != null) {
      final last = row + 12 - Tiles.gap;
      if (last <= end + 0.5) return math.max(0.0, end - last);
    }
    // 不裁也到不了代理组这一行顶着上边的位置：它留在屏幕里，列表整个露出来
    return 0;
  }

  /// 现在给展开区的裁剪量。它是展开那一刻定的；展开着的时候列表的高度变了（见
  /// [HomeGroupPicker.trimWithin]），收到至少留一行。
  double _trimNow(int count) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    return HomeGroupPicker.trimWithin(
      _groupTrim,
      listThen: _groupTrimList,
      listNow: HomeGroupPicker.listHeight(count, scale),
      item: HomeGroupPicker.itemHeight * scale,
    );
  }

  void _onGroupStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed && status != AnimationStatus.dismissed) return;
    // 走完的那一帧排完版以后再放手
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_groupC.isAnimating) setState(_groupFollow.finish);
    });
  }

  /// 记住这次用的节点、代理组、模式。还没有节点时不记。
  void _rememberLast(BuildContext context) {
    final proxies = context.read<HomeProxiesCubit>();
    final profileId = context.read<ProfileCubit>().state.profileId;
    final mode = context.read<VpnBloc>().state.clashMode?.currentMode;
    if (isDirectMode(mode)) {
      // 直连不经过节点：只记模式，不把直连和某个节点记成一对
      SettingsStorage.instance.rememberLastMode(profileId: profileId, mode: mode!);
      return;
    }
    final node = proxies.state.selectedGroupItem?.tag;
    if (node == null) return;
    SettingsStorage.instance.rememberLast(
      profileId: profileId,
      node: node,
      // 记的是代理组的名字：当前节点直接挂在默认组下时，是默认组，不是节点自己
      group: proxies.getSelectedGroup(),
      mode: mode,
    );
  }

  /// 选了代理组以后，过一会儿把列表收起来的那一次。
  Timer? _groupCloseTimer;

  void _setGroupOpen(bool open) {
    // 人自己开合了：之前排着的「过一会儿收起」作废，不然它会把重新打开的列表关掉
    _groupCloseTimer?.cancel();
    if (_groupOpen == open) return;
    if (_pageScroll.hasClients) {
      final position = _pageScroll.position;
      _groupFollow.start(
        opening: open,
        gapFromEnd: position.maxScrollExtent - position.pixels,
        measureSlack: () {
          final box = _contentKey.currentContext?.findRenderObject();
          final padding = 12 + barClearanceOf(context);
          final slack = box is RenderBox && position.maxScrollExtent <= 0
              ? (position.viewportDimension - box.size.height - padding).clamp(0.0, double.infinity)
              : 0.0;
          // 从收起的状态展开：顺便定下展开区这一次矮多少（收起期间保持不变）
          _groupTrim = _trimFor(slack: slack, closedMax: position.maxScrollExtent);
          _groupTrimList = HomeGroupPicker.listHeight(
            _groupView(context.read<HomeProxiesCubit>().state).$1.length,
            MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6),
          );
          return slack;
        },
      );
    }
    setState(() => _groupOpen = open);
    if (MediaQuery.disableAnimationsOf(context)) {
      _groupC.value = open ? 1 : 0;
    } else {
      open ? _groupC.forward() : _groupC.reverse();
    }
  }

  /// 刚连上的头两秒。
  bool _justConnected = false;
  Timer? _justConnectedTimer;

  /// 这一次连接里最后一个不为空的当前节点名。当前节点可以暂时为空（例如切到还没报出
  /// 选中项的自动选择组），新的节点出现时和它比，不和紧挨着的上一个状态比。离开已连接时清掉。
  String? _lastExitNode;

  /// 界面看不见时换了节点或出站模式：出口 IP 等回到前台再取。
  bool _exitIpStale = false;
  late final AppLifecycleListener _lifecycle;

  /// 鼠标操作的平台：到期还剩几天是按画的那一刻算的，应用常驻时过了零点要重画。每分钟看一次日期：
  /// 定时到零点的话，电脑睡过零点再醒来会晚很久。触控的平台没有这个定时器，回到前台时看一次。
  Timer? _dayCheck;
  int _day = HomePageMobile.clock().day;

  /// 换了节点或出站模式以后重新获取出口 IP。等 1 秒再取：测速时自动选择组可能接连换几次，只在停下以后
  /// 取一次。界面看不见时（后台、收进托盘）先不取：自动选择组定期测速也会换节点，没有人在看
  /// 的时候不去请求查询站点。
  void _refreshExitIp() {
    final state = WidgetsBinding.instance.lifecycleState;
    _exitIpStale = state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    if (_exitIpStale) return;
    context.read<HomeConnectCubit>().refresh(settle: const Duration(seconds: 1));
  }

  @override
  void initState() {
    super.initState();
    if (context.read<VpnBloc>().state.proxyState is ProxyStarted) {
      _unfold.value = 1;
      _lastExitNode = context.read<HomeProxiesCubit>().state.selectedGroupItem?.tag;
    }
    _lifecycle = AppLifecycleListener(
      onShow: () {
        if (_exitIpStale) _refreshExitIp();
        _checkDay();
      },
    );
    latencyVerdicts.tick.addListener(_onLatencyVerdict);
    connectPreparing.addListener(_onLatencyVerdict);
    if (isDesktopPlatform) {
      _dayCheck = Timer.periodic(const Duration(minutes: 1), (_) => _checkDay());
    }
  }

  void _checkDay() {
    final day = HomePageMobile.clock().day;
    if (day != _day) setState(() => _day = day);
  }

  /// 测速的超时过了：当前节点没有结果时从「--」换成「超时」，重画一次。
  void _onLatencyVerdict() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    desktopHomeShowsFailure.value = false;
    _lifecycle.dispose();
    latencyVerdicts.tick.removeListener(_onLatencyVerdict);
    connectPreparing.removeListener(_onLatencyVerdict);
    _groupC.dispose();
    _pageScroll.dispose();
    _connectFocus.dispose();
    _disconnectFocus.dispose();
    _justConnectedTimer?.cancel();
    _groupCloseTimer?.cancel();
    _dayCheck?.cancel();
    _unfold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 把内容的底边报给主框架：底板上那句「按右下角的电源键连接」被内容盖到时不显示
    // （矮窗口、分屏、字号很大）。只在这一页重建之后量一次，不是每帧
    if (MobileShellScope.has(context)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final box = _contentKey.currentContext?.findRenderObject();
        if (box is! RenderBox || !box.attached || !box.hasSize) return;
        final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
        if ((homeContentBottom.value - bottom).abs() > 0.5) homeContentBottom.value = bottom;
      });
    }
    final profileId = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.profileId,
    );
    final proxyState = context.select<VpnBloc, ProxyState>(
      (bloc) => bloc.state.proxyState,
    );
    // 测速结论只属于「这一次连接 + 这个订阅」：断开、重连、换订阅都清
    latencyVerdicts.useScope((profileId, proxyState is ProxyStarted));

    // 服务未安装时问一次装不装（见 showServiceInstallDialog）。启动时只弹一次；
    // 这里点了「以后再说」的，连接前还会再问（见 ensureServiceRunning）。
    // 状态来自 WindowsServiceCubit；加载完成后按状态触发一次弹窗副作用。
    final windowsServiceCubit = context.read<WindowsServiceCubit>();
    final windowsServiceState = context
        .select<WindowsServiceCubit, WindowsServiceState>(
          (cubit) => cubit.state,
        );
    if (!windowsServiceState.isLoading &&
        !_windowsServicePromptShown &&
        (windowsServiceState.status == WindowsServiceStatus.notInstalled ||
            windowsServiceState.status == WindowsServiceStatus.unknown)) {
      _windowsServicePromptShown = true;
      // 内核文件没有写成时装不上：不问，主页写着原因；写成以后连接前会问
      if (windowsServiceCubit.canInstall) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showNotInstalledDialog();
        });
      }
    }

    // 失败的类别留到下一次开始连接或连上为止（error 是一次性字段，下一次状态变化就清掉）：
    // 页头的「连接失败」跟着它（原因写在电源键上方，见 PowerHint），不跟着提示条一起消失
    final failure = context.select<VpnBloc, VpnErrorKind?>(
      (bloc) => bloc.state.failure,
    );
    final hasError = failure != null;
    // 宽屏的电源键在主页里：和手机悬浮栏用同一条判断
    final hasSub = powerOperable(profileId: profileId, state: proxyState);
    final phase = hasSub
        ? withPreparing(connectionPhaseOf(proxyState, hasError: hasError))
        : ConnectionPhase.idle;
    final connected = phase == ConnectionPhase.connected;
    // 和电视主屏同一种看法（见 tvHomeShowsFailure）：读这两下，被盖住、重新露出来时会重建
    desktopHomeShowsFailure.value =
        isDesktopPlatform &&
        hasSub &&
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled;

    return MultiBlocListener(
      listeners: [
        // 连上或断开之后出口变了：重新获取出口 IP
        BlocListener<VpnBloc, VpnState>(
          listenWhen: (previous, current) =>
              exitIpChanged(previous.proxyState, current.proxyState),
          listener: (context, state) {
            // 这一次取的就是最新的出口：界面看不见时换节点或出站模式留下的那次不用再取
            _exitIpStale = false;
            context.read<HomeConnectCubit>().refresh();
          },
        ),
        // 连接中换了节点：出口也变了，重新获取出口 IP。不取的话，在测不通的节点上取失败以后，
        // 换回能通的节点仍停在失败。中间经过「没有节点」也算换了：和这次连接里记住的上一个
        // 节点比（见 _lastExitNode）
        BlocListener<HomeProxiesCubit, HomeProxiesState>(
          listenWhen: (previous, current) =>
              context.read<VpnBloc>().state.proxyState is ProxyStarted && current.selectedGroupItem != null,
          listener: (context, state) {
            final node = state.selectedGroupItem!.tag;
            final last = _lastExitNode;
            _lastExitNode = node;
            if (exitNodeChanged(last, node)) _refreshExitIp();
          },
        ),
        // 离开已连接：忘掉这次连接的节点。连上和断开由上面的 exitIpChanged 管，重新连上后
        // 第一次出现的节点不和上一条连接的比
        BlocListener<VpnBloc, VpnState>(
          listenWhen: (previous, current) =>
              previous.proxyState is ProxyStarted && current.proxyState is! ProxyStarted,
          listener: (context, state) => _lastExitNode = null,
        ),
        // 展开和收起跟着「是不是已连接」走：连上就展开；一离开已连接（开始断开、出错）
        // 就开始收，不等到完全断开。等到完全断开再收，会比按下电源键晚一拍
        BlocListener<VpnBloc, VpnState>(
          listenWhen: (previous, current) =>
              (previous.proxyState is ProxyStarted) != (current.proxyState is ProxyStarted),
          listener: (context, state) {
            final on = state.proxyState is ProxyStarted;
            if (!on) _setGroupOpen(false);
            // 刚连上：给内核两秒报出当前节点（见 _buildNode）
            _justConnectedTimer?.cancel();
            if (on) {
              setState(() => _justConnected = true);
              _justConnectedTimer = Timer(const Duration(seconds: 2), () {
                if (mounted) setState(() => _justConnected = false);
              });
            } else if (_justConnected) {
              setState(() => _justConnected = false);
            }
            if (MediaQuery.disableAnimationsOf(context)) {
              _unfold.value = on ? 1 : 0;
            } else {
              on ? _unfold.forward() : _unfold.reverse();
            }
          },
        ),
        // 记住这次用的节点、代理组、模式：未连接时写「连接后使用」
        BlocListener<HomeProxiesCubit, HomeProxiesState>(
          // 节点换了，或者节点同名但换了代理组（两个组里可以有同名的节点）
          listenWhen: (previous, current) =>
              previous.selectedGroupItem?.tag != current.selectedGroupItem?.tag ||
              (previous.outboundGroups.lastOrNull?.tag ?? previous.defaultGroup) !=
                  (current.outboundGroups.lastOrNull?.tag ?? current.defaultGroup),
          listener: (context, state) => _rememberLast(context),
        ),
        // 测速结论只属于这一次连接：一离开「已连接」就清。build 里也会声明范围，但 build 是
        // 按帧取样的，一帧之内断开又连上时看不到中间那一下，所以这里按每一次状态变化来
        BlocListener<VpnBloc, VpnState>(
          listenWhen: (previous, current) =>
              previous.proxyState is ProxyStarted && current.proxyState is! ProxyStarted,
          listener: (context, state) =>
              latencyVerdicts.useScope((context.read<ProfileCubit>().state.profileId, false)),
        ),
        // 节点没换、只换了出站模式：也要记（断开后写的是最后用的那个模式）
        BlocListener<VpnBloc, VpnState>(
          listenWhen: (previous, current) =>
              current.proxyState is ProxyStarted &&
              previous.clashMode?.currentMode != current.clashMode?.currentMode,
          listener: (context, state) => _rememberLast(context),
        ),
        // 连接中切换了出站模式：出口也变了，重新获取出口 IP。直连时没有当前节点，切回来又是
        // 同一个节点，上面按节点名比的那一处看不到。上一个模式为空是刚连上、第一次收到模式，不取
        BlocListener<VpnBloc, VpnState>(
          listenWhen: (previous, current) =>
              current.proxyState is ProxyStarted &&
              previous.clashMode != null &&
              previous.clashMode?.currentMode != current.clashMode?.currentMode,
          listener: (context, state) => _refreshExitIp(),
        ),
      ],
      // 鼠标操作的平台、在桌面主框架里：从上到下三层（见 _buildDesktop）
      child: isDesktopPlatform && DesktopShellScope.has(context)
          // 连上、断开时换版式：旧的淡出，新的淡入
          ? MorphSwitch(
              // 和 _buildDesktop 里选版式的条件一致：连着就是已连接的版式
              stateKey: connected,
              focusNode: connected ? _disconnectFocus : _connectFocus,
              child: _buildDesktop(profileId: profileId, phase: phase, connected: connected, hasSub: hasSub),
            )
          : Scaffold(
        backgroundColor: Colors.transparent,
        // 主页没有输入框，键盘是别的页弹出的：平板的版式看窗口大小，不跟着键盘变矮
        resizeToAvoidBottomInset: touchShellOf(context) ? false : null,
        body: SafeArea(
          bottom: false,
          child: _inTouchShell(
            phase: phase,
            profileId: profileId,
            connected: connected,
            hasSub: hasSub,
          // 滚动区始终撑满可用的高度（Scaffold 的 body 给的高度总是有界的）。不撑满的话，内容比
          // 屏幕矮时它自己只有内容那么高：代理组展开的前一段是滚动区在长高（出站模式先被推到底），
          // 之后页面才开始滚，成了两段动作。撑满以后才量得出「底下空着多高」（见 ExpandFollow）
          page: SizedBox.expand(
              child: SingleChildScrollView(
            // 转屏时外面的主框架换了，这一份会重建：滚动位置按这个键恢复
            key: isDesktopPlatform ? null : const PageStorageKey('home-page'),
            controller: _pageScroll,
            physics: _pagePhysics,
            padding: EdgeInsets.fromLTRB(14, 12, 14, barClearanceOf(context)),
            child: Center(
              child: ConstrainedBox(
                // 桌面主框架里宽度由框架来限（靠着侧栏排）：这里再居中一次，内容会比别的页偏右
                constraints: BoxConstraints(maxWidth: DesktopShellScope.has(context) ? double.infinity : _contentMaxWidth),
                child: Column(
                  key: _contentKey,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 桌面主框架里品牌、状态词都在侧栏：这里换成和别的页一样的页面标题
                    KeyedSubtree(
                      key: _headerKey,
                      child: KeyedSubtree(
                        key: const ValueKey('home-header'),
                        child: DesktopShellScope.has(context)
                            // 别的页标题栏比内容每边宽出 edgeInset；这一页的内容边距是定死的，标题往外挪同样多，
                            // 各页标题的左边才在同一条线上
                            ? Transform.translate(
                                offset: Offset(
                                  Directionality.of(context) == TextDirection.rtl ? PageTitle.edgeInset : -PageTitle.edgeInset,
                                  0,
                                ),
                                child: PageTitle(title: S.of(context).navHome),
                              )
                            : _buildHeader(phase),
                      ),
                    ),
                    if (hasSub)
                      KeyedSubtree(key: _stripKey, child: KeyedSubtree(key: const ValueKey('home-strip'), child: BlocBuilder<HomeConnectCubit, HomeConnectState>(
                        // 出口 IP 的状态只有这一行用：它变了只重建这一行，不带着整页
                        builder: (context, ipState) => _buildStrip(phase, ipState),
                      )))
                    else
                      SizedBox(height: pointerExtent(48)),
                    // 订阅那几块看的是有没有订阅；电源键看的是 hasSub（连着的时候订阅没了仍能断开）
                    if (profileId <= 0)
                      const NoSubscriptionTile()
                    else ...[
                      KeyedSubtree(key: _subscriptionKey, child: KeyedSubtree(key: const ValueKey('home-subscription'), child: _buildSubscription(profileId))),
                      KeyedSubtree(key: _nodeKey, child: _buildNode(connected, profileId)),
                      _buildUnfold(),
                    ],
                    // 不在手机主框架里（桌面、宽屏）时没有悬浮栏：电源键放在主页里
                    if (!MobileShellScope.has(context) && !DesktopShellScope.has(context))
                      Padding(
                        padding: const EdgeInsets.only(top: 16, right: 2),
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: PowerButton(
                            phase: phase,
                            enabled: hasSub,
                            onTap: () {
                              if (!hasSub) {
                                context.push(AppRouter.editSub);
                              } else if (connected) {
                                requestDisconnect(context);
                              } else if (phase == ConnectionPhase.connecting) {
                                requestCancelConnect(context);
                              } else {
                                requestConnect(context);
                              }
                            },
                          ),
                        ),
                      ),
                    // 代理组开合期间垫在最底下的一段空白：收起时等于页面底下原本空着的高度，
                    // 展开到头时为零。有了它，页面从第一帧起就能跟着往上走（见 _pagePixelsFor）
                    if (_groupFollow.active)
                      AnimatedBuilder(
                        animation: _groupT,
                        builder: (context, _) => SizedBox(height: _groupFollow.padFor(_groupT.value)),
                      ),
                  ],
                ),
              ),
            ),
          ),
          ),
          ),
        ),
      ),
    );
  }

  /// 平板和鼠标操作的平台上的主页，节点那一栏列哪个代理组。用配置里的默认出站：没连接时内核还没有报代理组。默认出站
  /// 不是代理组（直连、单个节点）时用第一个代理组；配置没读出来、里面没有代理组时为 null。
  String? _paneGroup(int profileId) =>
      context.select<SubscriptionItemCubit, String?>((c) => _paneGroupIn(c.state, profileId));

  static String? _paneGroupIn(SubscriptionItemsState state, int profileId) {
    final config = state.items[profileId]?.singBox;
    final groups = config?.groups ?? const <Outbound>[];
    if (config == null || groups.isEmpty) return null;
    final preferred = config.defaultGroup;
    return groups.any((g) => g.tag == preferred) ? preferred : groups.first.tag;
  }

  /// 平板上的主页：屏幕放得下，节点不用点开，直接铺在旁边（横屏）或下面（竖屏）。没连接时也列出
  /// 订阅里的节点，连上前后是同一个版式。放不下时（横过来的手机）、以及不在这个框架里时，用 [page]。
  Widget _inTouchShell({
    required ConnectionPhase phase,
    required int profileId,
    required bool connected,
    required bool hasSub,
    required Widget page,
  }) {
    if (!touchShellOf(context)) return page;
    final l10n = S.of(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    // 页面区够宽时框架不限宽：单列的那一页自己限
    final column = Align(
      alignment: AlignmentDirectional.topStart,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: shellColumnMaxWidth), child: page),
    );
    // 连着的时候订阅没了：状态照实写，没有节点可列
    if (profileId <= 0 && hasSub) return column;

    final title = Padding(
      padding: const EdgeInsets.fromLTRB(14 - PageTitle.edgeInset, 12, 14 - PageTitle.edgeInset, 0),
      child: PageTitle(title: l10n.navHome),
    );
    if (profileId <= 0) {
      return LayoutBuilder(
        builder: (context, box) => homeShellLayoutOf(box.biggest, textScale: textScale) == HomeShellLayout.page
            ? page
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title,
                  Expanded(
                    child: EmptyAction(
                      title: l10n.noSubscriptionsYet,
                      tip: l10n.firstRunHint,
                      actionKey: const ValueKey('home-add-subscription'),
                      actionLabel: l10n.addSubscription,
                      onAction: () => context.push(AppRouter.editSub),
                    ),
                  ),
                ],
              ),
      );
    }

    // 这几块要订阅状态：在这里建好，不放进下面按大小排版的回调里
    final subscription = _buildSubscription(profileId);
    final node = _buildNode(connected, profileId);
    final direct = connected && isDirectMode(context.select<VpnBloc, String?>((b) => b.state.clashMode?.currentMode));
    final loaded = context.select<SubscriptionItemCubit, bool>((c) => c.state.items[profileId]?.singBox != null);
    // 配置文件不存在或解析不了，也没有上一次的配置：要和「还在读」分开
    final unreadable = !loaded &&
        context.select<SubscriptionItemCubit, bool>((c) => c.state.items[profileId]?.syncStatus == SyncStatus.error);
    final group = _paneGroup(profileId);
    final status = Column(
      key: const ValueKey('home-pane-status'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) => BlocBuilder<HomeConnectCubit, HomeConnectState>(
            builder: (context, ipState) => _buildStrip(phase, ipState, width: box.maxWidth),
          ),
        ),
        subscription,
        node,
        _buildUnfold(withGroups: false),
      ],
    );
    // 节点那一栏没有节点可列时写一句为什么；配置还在读时先空着
    final note = direct
        ? l10n.directNoProxy
        : unreadable
        ? l10n.syncFailureFileUnreadable
        : loaded && group == null
        ? l10n.noProxies
        : null;
    final nodes = !direct && !loaded && !unreadable
        ? const SizedBox.expand()
        : note != null
        ? Center(
            key: ValueKey(
              direct
                  ? 'home-direct-note'
                  : unreadable
                  ? 'home-nodes-unreadable'
                  : 'home-no-nodes',
            ),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                note,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTone.of(context).mut),
              ),
            ),
          )
        : KeyedSubtree(
            key: _nodesKey,
            // 各订阅的代理组常常同名：滚动位置按订阅分开存，换订阅时是新的一份
            child: KeyedSubtree(
              key: PageStorageKey('home-nodes-$profileId'),
              // 节点列表自己也是一个 Scaffold：同样不让开键盘
              child: Builder(
                builder: (context) => MediaQuery.removeViewInsets(
                  context: context,
                  removeBottom: true,
                  child: widget.nodesPane ?? ProxiesPageMobile(embedded: true, group: group),
                ),
              ),
            ),
          );
    return LayoutBuilder(
      builder: (context, box) {
        Widget scrolled({required double right, required double bottom}) => SingleChildScrollView(
          // 换版式时这一份会重建：滚动位置按这个键恢复，和一整页的那一份分开
          key: const PageStorageKey('home-status'),
          // 主滚动控制器只归节点列表：两段都挂上去时，焦点不在滚动区里按翻页键，找不到唯一能滚的那一份会抛异常
          primary: false,
          padding: EdgeInsetsDirectional.fromSTEB(14, 0, right, bottom),
          child: status,
        );
        return switch (homeShellLayoutOf(box.biggest, textScale: textScale)) {
          // 横过来的手机：铺满页面区，和节点页、订阅页一样宽
          HomeShellLayout.page => page,
          HomeShellLayout.split => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 状态占 5/12，但不比手机的一列窄（出口 IP 和网速要并排放得下），最多一半。
                    // 节点列表自己左边有 14 的边距：两栏之间一共隔 20
                    SizedBox(
                      width: math.max(box.maxWidth * 5 / 12, math.min(372.0, box.maxWidth / 2)),
                      // 按 Tab 先走完这一栏再到节点：不按左右两栏的高低来回跳
                      child: FocusTraversalGroup(child: scrolled(right: 6, bottom: barClearanceOf(context))),
                    ),
                    Expanded(child: FocusTraversalGroup(child: nodes)),
                  ],
                ),
              ),
            ],
          ),
          HomeShellLayout.stacked => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              // 状态那一段最多占到留给节点 280 为止，再高就自己滚
              // 宽度不限到 640：下面的节点铺满页面区，两段的右边要对齐
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: math.max(0.0, box.maxHeight - 60 - 280)),
                child: scrolled(right: 14, bottom: 12),
              ),
              Expanded(child: nodes),
            ],
          ),
        };
      },
    );
  }

  /// 鼠标操作的平台上的主页。
  ///
  /// 手机上节点收在一行里、点开才展开，因为屏幕只有一列宽。电脑的窗口宽，从上到下三层：
  /// 1. 走的哪个节点（这一页最大的字，名字自己带国旗时前面一面大的），下面一行是「已连接」和订阅
  ///    还剩多少，右上角是「断开」；再下面是此刻的网速和铺满整宽的最近一分钟的曲线。没有自己的
  ///    底色：连没连上由窗口的外框说。没连接时是另一种版式（[_buildDesktopIdle]）。
  /// 2. 一排：出站模式和它的一句说明在左，出口在右。
  /// 3. 换节点：正在用的那一个代理组，上面一行是组名和「测速」，下面整宽的列表，点一下就换。
  ///    占掉剩下的高度；剩下的放不下两行节点时（窗口矮、字号大）整页一起滚动。
  Widget _buildDesktop({
    required int profileId,
    required ConnectionPhase phase,
    required bool connected,
    required bool hasSub,
  }) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    Widget line() => SizedBox(height: 1, child: ColoredBox(color: tone.track));
    // 连接失败：没连接的版式里状态是红的。跟着阶段走：失败后重试、前置检查还在走的那一段
    // 阶段已经是连接中，标题和原因不再写上一次的失败
    final failed = phase == ConnectionPhase.failed;
    // 还没有订阅：和没连接是同一个版式，主动作是添加订阅。只在内核停着时走这里（这时阶段是未连接）。
    // 内核不在停止状态时订阅没了（被删掉），照内核的阶段显示：连着要看得见「已连接」和「断开」，
    // 启动中、停止中要看得见状态和「取消」
    if (profileId <= 0 && phase == ConnectionPhase.idle) return _buildDesktopEmpty();
    // 没连接是另一种版式，不是已连接的灰色版
    if (!connected) return _buildDesktopIdle(profileId: profileId, phase: phase, failed: failed);
    final mode = context.select<VpnBloc, String?>((b) => b.state.clashMode?.currentMode);
    // 内核给的几个模式（三个词）：量它们写成一行要多宽
    final modes = context.select<VpnBloc, List<String>?>((b) => b.state.clashMode?.modes);
    final modeLabels = [for (final m in modes ?? const <String>[]) clashModeLabel(l10n, m)];
    final modeHint = switch (mode?.toLowerCase()) {
      'rule' => l10n.modeRuleHint,
      'global' => l10n.modeGlobalHint,
      'direct' => l10n.modeDirectHint,
      _ => null,
    };
    // 在这里建好（它要订阅状态）：不能放进下面按宽度排版的回调里
    // 连着的时候订阅没了（profileId 是 0）也照画：状态词和内核报的节点都还在，只是没有订阅那一行
    final nodeHero = _deskNode(profileId);
    // 主页只管正在用的那一个代理组（和手机主页一样）；别的组在节点页
    // 默认出站不是代理组（直连、单个节点）时列第一个代理组，和平板一样
    final homeGroup =
        _paneGroup(profileId) ?? context.select<HomeProxiesCubit, String?>((c) => c.state.defaultGroup);
    // 默认组能不能手动选。直连时 HomeProxiesCubit 是空的，看配置；一个组都没有时没有默认组
    final canPick = context.select<SubscriptionItemCubit, bool>((c) {
      final config = c.state.items[profileId]?.singBox;
      if (config == null || config.groups.isEmpty) return false;
      final group = config.defaultGroup;
      return config.outbounds.any((o) => o.tag == group && o.type == OutboundType.selector);
    });
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) {
          // 块（按钮、切换、分隔线）到两边 edge；不在块里的字到 textEdge
          const edge = DesktopLook.blockEdge, textEdge = DesktopLook.textEdge;
          // 窗口很宽时每一层都铺满内容区：曲线是这一段的底边，停在中间像是没画完；
          // 下面的节点比一张表宽时排成多列（见 ProxiesPageMobile），右边和曲线一起到内容区的边上
          // 出口那一段：「出口」两个字和地址胶囊、刷新键。胶囊最宽 220（写得下完整的 IPv4）；
          // 窄的时候让到 150，长地址截断
          final chipBeside = box.maxWidth < 580 ? 150.0 : 220.0;
          final exitLabel = '${l10n.exitIpShort}  ';
          // 出站模式的三个词都写成一行、不缩小、左右至少留 6（选中的那一格有底色，字不贴着边）要多宽；
          // 出口那一段最多多宽（胶囊按最宽的算）
          const modeStyle = TextStyle(fontSize: AppType.s13);
          final modeNeed = labelsWidth(context, modeLabels, style: modeStyle, pad: 6);
          final exitMax = textLineWidth(context, exitLabel, const TextStyle(fontSize: 12)) + chipBeside + _MiniButton.widthOn(context);
          final exitBelow = modeNeed > box.maxWidth - edge * 2 - 12 - exitMax;
          // 出口自己占一行时不用再让
          final chipMax = exitBelow ? 220.0 : chipBeside;
          final exit = <Widget>[
            ExcludeSemantics(child: Text(exitLabel, style: TextStyle(fontSize: 12, color: tone.mut))),
            KeyedSubtree(
              key: const ValueKey('home-strip'),
              child: BlocBuilder<HomeConnectCubit, HomeConnectState>(
                builder: (context, ipState) =>
                    _buildStrip(phase, ipState, width: chipMax / 0.46, bare: true, speed: false, tight: true),
              ),
            ),
          ];
          // 内容区不够宽：出站模式的那一句说明写在那一排的下面。同排时开关和说明平分开关所在的那一段
          // （出口同排时扣掉出口），开关分到的一半放不下三个词时也写到下面，三个词不折成两行
          final modeRow = box.maxWidth - edge * 2 - (exitBelow ? 0 : 12 + exitMax);
          final hintBelow = box.maxWidth < 660 || (modeRow - 14) / 2 < modeNeed;
          final above = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 第一层：走的哪个节点、断开、此刻的网速和曲线
              Column(
                key: const ValueKey('home-band'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(textEdge, 18, edge, 0),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: KeyedSubtree(key: const ValueKey('home-header'), child: nodeHero)),
                        const SizedBox(width: 20),
                        // 断开：侧栏的开关在别的页面上用
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Capsule(
                            key: const ValueKey('home-disconnect'),
                            focusNode: _disconnectFocus,
                            size: CapsuleSize.header,
                            color: DesktopLook.fill(tone),
                            ghost: false,
                            onTap: () => requestDisconnect(context),
                            child: CapsuleLabel(l10n.actionDisconnect, size: CapsuleSize.header, color: tone.sel),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(textEdge, 18, textEdge, 0),
                    // App 打开时内核已经连着（没看到这一次连接的开始）就没有「本次」：两个网速占满这一行
                    child: ValueListenableBuilder<DateTime?>(
                      valueListenable: LiveTraffic.since,
                      builder: (context, since, _) => Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Expanded(flex: 3, child: KeyedSubtree(key: ValueKey('home-speed'), child: SpeedHistory(hero: true))),
                          if (since != null) ...const [
                            SizedBox(width: 16),
                            // 这一次连接连了多久、用了多少：靠右，压在读数的底线上
                            Flexible(
                              flex: 2,
                              child: Padding(
                                padding: EdgeInsets.only(bottom: 4),
                                child: Align(alignment: AlignmentDirectional.bottomEnd, child: SessionUsage()),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    height: _waveHeight,
                    child: KeyedSubtree(
                      key: const ValueKey('home-wave'),
                      child: SpeedHistory.wave(
                        fill: DesktopLook.sheet(tone, Theme.of(context).brightness),
                        line: DesktopTone.of(context).accent,
                        trail: DesktopTone.of(context).trail,
                      ),
                    ),
                  ),
                ],
              ),
              // 第二层：一排——出站模式和它的一句说明在左，出口在右。没有订阅时整层不画
              if (hasSub) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: edge),
                  child: KeyedSubtree(
                    key: const ValueKey('home-status'),
                    child: SizedBox(
                      // 取整：下面的分隔线和节点列表才落在整像素上
                      height: MediaQuery.textScalerOf(context).scale(56).clamp(56.0, 68.0).roundToDouble(),
                      child: Row(
                        children: [
                          // 开关和说明占一整段：它们用不完的宽度留在这一段里，出口才顶到右边
                          Expanded(
                            child: Row(
                              children: [
                                // 窄的时候开关跟着收窄，不把出口挤出去
                                Flexible(
                                  // 说明写在下面一行时，这一排空着的地方都给开关
                                  fit: hintBelow ? FlexFit.tight : FlexFit.loose,
                                  child: Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    widthFactor: hintBelow ? null : 1,
                                    child: KeyedSubtree(
                                      key: const ValueKey('home-mode'),
                                      child: ConstrainedBox(
                                        // 按最长的那个词留出左右的空，和别的页的切换一样
                                        constraints: BoxConstraints(
                                          maxWidth: labelsWidth(context, modeLabels, style: modeStyle, pad: SegmentCell.pad),
                                        ),
                                        child: ClashModeSwitch(
                                          itemHeight: deskExtent(context, PointerDensity.segment),
                                          style: modeStyle,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                if (!hintBelow) ...[
                                  const SizedBox(width: 14),
                                  // 那一句说明够宽时写在这一排里；不够宽时写在这一排的下面一行（见下）
                                  Expanded(
                                    child: modeHint == null
                                        ? const SizedBox.shrink()
                                        : Text(
                                            modeHint,
                                            key: const ValueKey('home-mode-hint'),
                                            // 字多的语言折成两行，这一排放得下
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(fontSize: 12, height: 1.4, color: tone.mut),
                                          ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (!exitBelow) ...[const SizedBox(width: 12), ...exit],
                        ],
                      ),
                    ),
                  ),
                ),
                // 三个词和出口放不进一排：出口自己占一行，靠左，三个词不折成两截
                if (exitBelow)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(textEdge, 0, edge, 4),
                    child: Row(children: exit),
                  ),
                // 出站模式的那一句说明：这一排放不下时自己占一行，不丢掉（三个词不解释，新用户不知道选哪个）
                if (modeHint != null && hintBelow)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(textEdge, 0, textEdge, 8),
                    child: Text(
                      modeHint,
                      key: const ValueKey('home-mode-hint'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: tone.mut, height: 1.4),
                    ),
                  ),
              ],
              Padding(padding: const EdgeInsets.symmetric(horizontal: edge), child: line()),
              const SizedBox(height: 6),
            ],
          );
          // 第三层：换节点
          final nodes = KeyedSubtree(
            key: const ValueKey('home-nodes'),
            // 直连时没有在用的节点：写怎样才能选，不说「暂无节点」（订阅里有）；
            // 换了模式也不能手动选时，只写不经过节点
            child: isDirectMode(mode)
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        canPick ? l10n.directNodesHint : l10n.directNoProxy,
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: tone.mut),
                      ),
                    ),
                  )
                : widget.nodesPane ?? ProxiesPageMobile(embedded: true, group: homeGroup),
          );
          final minNodes = deskExtent(context, _minNodesHeight);
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: above),
              SliverLayoutBuilder(
                builder: (context, view) => SliverToBoxAdapter(
                  child: SizedBox(
                    height: math.max(minNodes, view.viewportMainAxisExtent - view.precedingScrollExtent),
                    child: nodes,
                  ),
                ),
              ),
            ],
          );
          },
        ),
      ),
    );
  }

  /// 鼠标操作的平台上还没有订阅时的主页：第一次打开看到的就是它。
  ///
  /// 和没连接的那一页是同一个版式（加了订阅以后只换字和按钮，位置不跳）：标志，「还没有订阅」，
  /// 一句话说下一步和订阅从哪里来，一颗「添加订阅」，下面一行小字写快捷键。
  Widget _buildDesktopEmpty() {
    final l10n = S.of(context);
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: KeyedSubtree(
          key: const ValueKey('home-empty'),
          child: EmptyAction(
            title: l10n.noSubscriptionsYet,
            tip: l10n.firstRunHint,
            actionKey: const ValueKey('home-empty-add'),
            actionLabel: l10n.addSubscription,
            onAction: () => GoRouter.maybeOf(context)?.push(AppRouter.editSub),
            // 这一页没有标题，正居中
            bottomInset: 0,
            shortcut: l10n.shortcutHint(desktopShortcutLabel(DesktopCommand.addSubscription, macOS: mac)),
          ),
        ),
      ),
    );
  }

  /// 鼠标操作的平台上没连接时的主页。
  ///
  /// 这时这一页只有一件事可做：连接。所以不沿用已连接的版式（带、读数、节点列表都没有内容），
  /// 而是中间一组、上下留足空：标志，状态，连接后会用哪个节点（一行小字），一个连接按钮。
  /// 连接失败是同一个版式：状态换成红色，下面一行写原因，按钮写「重试」。
  /// 最下面一行小字是订阅和现在的出口（没连接时是本机自己的出口）。
  Widget _buildDesktopIdle({required int profileId, required ConnectionPhase phase, required bool failed}) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final connecting = phase == ConnectionPhase.connecting;
    final last = SettingsStorage.instance.lastUsedFor(profileId);
    final lastDirect = isDirectMode(last?.mode);
    final willName = lastDirect ? l10n.directNoProxy : last?.node;
    final subName = context.select<SubscriptionItemCubit, String?>((c) => c.state.items[profileId]?.profile?.name);
    final entry = _watchEntry(profileId);
    final title = failed
        ? l10n.connectFailed
        : phase == ConnectionPhase.connecting
        ? l10n.connecting
        : phase == ConnectionPhase.disconnecting
        // 写状态（「正在断开」），不写成动作
        ? l10n.a11yDisconnecting
        : l10n.notConnected;
    final quiet = TextStyle(fontSize: 12, color: tone.mut, height: 1.4);
    final openLogs = DesktopShellScope.openLogsOf(context);
    // 订阅快用完、快到期或已经到期：写在订阅名后面，写法和已连接时状态带里的一样。平时不写
    final profile = entry?.profile;
    final sub = entry == null || profile == null
        ? null
        : summarizeSubscription(
            usedBytes: entry.usedData,
            totalBytes: entry.totalData,
            expireAt: expiryDate(profile.expireAt),
            now: HomePageMobile.clock(),
          );
    final subAlarm = [
      if (sub != null && sub.trafficAlarm)
        sub.traffic == TrafficKind.exhausted
            ? l10n.dataUsedUp
            : l10n.remainingShort('${sub.trafficNumber} ${sub.trafficUnit}'),
      if (sub != null && sub.expiryAlarm)
        switch (sub.expiry) {
          ExpiryKind.today => l10n.expiresToday,
          ExpiryKind.expired => l10n.expiredWord,
          _ => l10n.expiresInDays(sub.days),
        },
    ].join(' · ');
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: KeyedSubtree(
          key: const ValueKey('home-idle'),
          child: Column(
            children: [
              Expanded(
                child: PixelCenter(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const AsleepLogo(key: ValueKey('home-idle-logo')),
                        const SizedBox(height: 28),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // 连接还在进行：转圈在状态词旁边，不在「取消」那颗键里（在键里读起来像「正在取消」）
                            if (connecting && !MediaQuery.disableAnimationsOf(context)) ...[
                              SizedBox.square(
                                key: const ValueKey('home-idle-progress'),
                                dimension: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: tone.mut),
                              ),
                              const SizedBox(width: 10),
                            ],
                            Flexible(
                              child: Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                    color: failed ? tone.bad : tone.ink,
                                  ),
                                ),
                            ),
                            // 右边留同样宽：状态词仍在正中，从「未连接」换成「连接中」时字不横跳
                            if (connecting && !MediaQuery.disableAnimationsOf(context)) const SizedBox(width: 26),
                          ],
                        ),
                        // 连接失败：下面一行写原因
                        ValueListenableBuilder<String?>(
                          valueListenable: DesktopLog.failureReason,
                          builder: (context, detail, _) {
                            // 有固定说法的类别写固定说法，其余写内核给的那一行；都没有就不写
                            final kind = context.select<VpnBloc, VpnErrorKind?>((b) => b.state.failure);
                            final reason = !failed
                                ? null
                                : DesktopStatus.reasonText(l10n, kind ?? VpnErrorKind.other, detail);
                            if (reason == null) return const SizedBox.shrink();
                            // 前面有一句「怎么办」时分开排：那一句是固定的说明，整句写出；下面的原文
                            // 字小一号、颜色更淡，最多 2 行，悬停看全文，旁边能复制（那一句可能让人把原文发出去）
                            final cut = reason.indexOf('\n');
                            final rawText = cut < 0 ? reason : reason.substring(cut + 1);
                            return Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 420),
                                // 出现时读给读屏：这一页上原因只写在这里
                                child: Semantics(
                                  liveRegion: true,
                                  // 能选中、能复制：原因常要贴给别人看
                                  child: SelectionArea(
                                    // 右键的「复制」复制原文（没有提示句时就是整条），不用先选中（macOS 上右键会把选区换成一个词）
                                    contextMenuBuilder: (context, region) =>
                                        buildTextMenu(context, region.contextMenuAnchors, [
                                          ContextMenuButtonItem(
                                            type: ContextMenuButtonType.copy,
                                            onPressed: () {
                                              Clipboard.setData(ClipboardData(text: rawText));
                                              region.hideToolbar();
                                            },
                                          ),
                                        ]),
                                    child: cut < 0
                                        ? Text(
                                            reason,
                                            key: const ValueKey('home-idle-reason'),
                                            textAlign: TextAlign.center,
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                            style: quiet,
                                          )
                                        : Column(
                                            key: const ValueKey('home-idle-reason'),
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                reason.substring(0, cut),
                                                textAlign: TextAlign.center,
                                                style: quiet.copyWith(color: tone.ink),
                                              ),
                                              const SizedBox(height: 4),
                                              _RawReason(
                                                text: rawText,
                                                style: quiet.copyWith(fontSize: 11),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        if (willName != null) ...[
                          const SizedBox(height: 10),
                          // 连接后会用哪个：一行小字，不是这一页的标题
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            // 一段字，放不下时从末尾截断；读屏读成一句
                            child: FullTextTip(
                              message: displayNodeName(willName),
                              // 和节点列表一个写法：「|」前面的名字加粗，后面的说明淡色
                              child: Text.rich(
                                TextSpan(
                                  text: '${l10n.willUse}  ',
                                  children: [
                                    TextSpan(
                                      text: splitNodeName(willName).primary,
                                      style: TextStyle(fontWeight: FontWeight.w600, color: tone.ink),
                                    ),
                                    if (splitNodeName(willName).secondary case final note?) TextSpan(text: '  $note'),
                                  ],
                                ),
                                key: const ValueKey('home-idle-node'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, color: tone.mut, height: 1.4),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 36),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: 4,
                          children: [
                            // 连接失败时按钮跟着原因走：订阅的配置内核读不了、或者读不到当前订阅的配置文件，
                            // 再连一次也一样，按钮是「更新订阅」，更新好了接着连接
                            ValueListenableBuilder<String?>(
                              valueListenable: DesktopLog.failureReason,
                              builder: (context, detail, _) {
                                final kind = context.select<VpnBloc, VpnErrorKind?>((b) => b.state.failure);
                                final hint = failed && (kind ?? VpnErrorKind.other) == VpnErrorKind.other && detail != null
                                    ? VpnErrorText.hintOf(detail)
                                    : null;
                                final update = !connecting && (hint == VpnErrorHint.badConfig || (failed && kind == VpnErrorKind.configMissing));
                                // 直接看这个订阅的更新状态：读不到配置文件时条目没有 profile，_watchEntry 给的是 null。
                                // 条目还在从文件读（isLoading）时 syncStatus 也是 loading，那不算在更新
                                final syncing = context.select<SubscriptionItemCubit, bool>((c) {
                                  final e = c.state.items[profileId];
                                  return e != null && !e.isLoading && e.syncStatus == SyncStatus.loading;
                                });
                                return IdleActionButton(
                                  key: const ValueKey('home-idle-connect'),
                                  focusNode: _connectFocus,
                                  // 连接中：这颗键变成「取消」，点了停下这一次连接
                                  label: connecting
                                      ? l10n.cancel
                                      : update
                                      ? l10n.syncSubscription
                                      : failed
                                      ? l10n.retry
                                      : l10n.actionConnect,
                                  spokenLabel: connecting ? l10n.actionCancelConnect : null,
                                  quiet: connecting,
                                  // 订阅正在更新：转一圈，不接第二次
                                  busy:
                                      phase == ConnectionPhase.disconnecting ||
                                      (update && syncing),
                                  onTap: () => connecting
                                      ? requestCancelConnect(context)
                                      : update
                                      ? _syncThenConnect(profileId)
                                      : requestConnect(context),
                                );
                              },
                            ),
                            if (failed && openLogs != null)
                              IdleActionButton(
                                key: const ValueKey('home-idle-logs'),
                                label: l10n.viewLogs,
                                quiet: true,
                                onTap: openLogs,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              // 最下面一行：订阅是哪个，现在的出口
              Padding(
                padding: const EdgeInsets.fromLTRB(DesktopLook.textEdge, 0, DesktopLook.blockEdge, 10),
                child: LayoutBuilder(
                  builder: (context, line) {
                    final exitLabel = '${l10n.exitIpShort}  ';
                    final exitFixed = textLineWidth(context, exitLabel, quiet) + _MiniButton.widthOn(context);
                    final failNeed = _SubSyncFailed.minWidthOn(context) + 8;
                    // 更新失败那一行和红字各占一半（见下）
                    final subNeed = !_syncFailedShown(entry)
                        ? 0.0
                        : subName != null && subAlarm.isNotEmpty
                        ? failNeed * 2
                        : failNeed;
                    // 和出口放不进一行（窗口窄、系统字号调大）：出口写到下面一行
                    final exitBelow = line.maxWidth - 12 - exitFixed - 220 < subNeed;
                    // 更新失败的原因有几行时，名字和红字对着它的第一行（那一行上面留了 2）
                    final wraps = _syncFailedShown(entry) && syncFailureWraps(entry?.failure);
                    final firstLine = EdgeInsets.only(top: wraps ? 2 : 0);
                    // 量这一段有多宽：更新失败那一行最多占满它（见下）
                    final subLine = LayoutBuilder(
                        builder: (context, room) => Row(
                        crossAxisAlignment: wraps ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                        children: [
                          // 后面跟着更新失败那一行时：名字最多 180。那一行先按自己的宽度排，名字用剩下的：
                          // 窗口窄的时候先截断的是名字，「重试」留着
                          if (subName != null && _syncFailedShown(entry))
                            Flexible(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 180),
                                child: FullTextTip(
                                  message: subName,
                                  child: Padding(
                                    padding: firstLine,
                                    child: Text(subName, maxLines: 1, overflow: TextOverflow.ellipsis, style: quiet),
                                  ),
                                ),
                              ),
                            )
                          else if (subName != null)
                            Flexible(
                              child: FullTextTip(
                                message: subName,
                                child: Text(subName, maxLines: 1, overflow: TextOverflow.ellipsis, style: quiet),
                              ),
                            ),
                          // 红字不截断：放不下时换行，先截断的是名字
                          if (subName != null && subAlarm.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: math.max(0, room.maxWidth * (_syncFailedShown(entry) ? 0.5 : 1) - 8),
                              ),
                              child: Padding(
                                padding: firstLine,
                                child: Text(
                                  subAlarm,
                                  key: const ValueKey('home-idle-sub-alarm'),
                                  style: quiet.copyWith(color: tone.bad),
                                ),
                              ),
                            ),
                          ],
                          if (_syncFailedShown(entry)) ...[
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: math.max(
                                  0,
                                  // 换行的长句占不满时也给名字留出地方
                                  room.maxWidth *
                                          (subName == null
                                              ? 1
                                              : subAlarm.isNotEmpty
                                              ? 0.5
                                              : wraps
                                              ? 0.85
                                              : 1) -
                                      8,
                                ),
                              ),
                              child: _SubSyncFailed(
                                profileId: profileId,
                                failure: entry?.failure,
                                nodes: _failedNames(entry),
                                busy: entry?.syncStatus == SyncStatus.loading,
                                color: tone.mut,
                              ),
                            ),
                          ],
                        ],
                      ),
                      );
                    final exit = <Widget>[
                      ExcludeSemantics(child: Text(exitLabel, style: quiet)),
                      KeyedSubtree(
                        key: const ValueKey('home-strip'),
                        child: BlocBuilder<HomeConnectCubit, HomeConnectState>(
                          builder: (context, ipState) => _buildStrip(
                            phase,
                            ipState,
                            width: (exitBelow ? (line.maxWidth - exitFixed).clamp(0.0, 220.0) : 220.0) / 0.46,
                            bare: true,
                            speed: false,
                            tight: true,
                          ),
                        ),
                      ),
                    ];
                    if (!exitBelow) {
                      return Row(children: [Expanded(child: subLine), const SizedBox(width: 12), ...exit]);
                    }
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [subLine, Row(children: exit)],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 更新 [profileId] 这个订阅（和主页上订阅更新失败那一行的「重试」同一条路），更新好了接着连接。
  /// 没更新成功时不连接：失败的原因写在页面最下面那一行。
  void _syncThenConnect(int profileId) {
    syncFromSubscriptionsPage(context, context.read<SubscriptionItemCubit>(), profileId, S.of(context)).then((ok) {
      if (ok && mounted) requestConnect(context);
    });
  }

  /// 在 [group] 里手动选别的成员，能不能换到 [node] 以外的节点。自动选择组不能手动选；成员是
  /// 分组的，看它里面（包括再往里的分组）有没有别的节点。直连不是节点，在哪一层都不算；内核
  /// 没有报告的分组看不到里面有什么，也不算。
  bool _canSwitchNode(ClientGroup group, String node) {
    if (!group.selectable) return false;
    final all = context.read<VpnBloc>().state.groups ?? const <ClientGroup>[];
    bool isGroup(ClientGroupItem item) => item.type == OutboundType.selector || item.type == OutboundType.urltest;
    // 叶子只有名字：直连和分组按各组成员里写的类型认。叶子里的分组是内核没有报告的
    final notNodes = {
      for (final g in [...all, group])
        for (final item in g.items ?? const <ClientGroupItem>[])
          if (item.type == OutboundType.direct || isGroup(item)) item.tag,
    };
    return (group.items ?? const <ClientGroupItem>[])
        .where((item) => item.tag != group.selected)
        .expand((item) => isGroup(item) ? leafNodes(item.tag, all) : [item.tag])
        .any((tag) => tag != node && !notNodes.contains(tag));
  }

  /// 网速曲线占多高。
  static const double _waveHeight = 80;

  /// 电脑的主页上节点那一段至少多高：表头、一个小标题和两行节点。
  static const double _minNodesHeight = 148;

  /// 电脑上主页的最上面（只在已连接时画）：国旗（节点名自己带的才有）、节点名（这一页最大的字）和
  /// 它是怎么选出来的，下面一行是「已连接」和订阅。这里不能点（要换节点，下面就是列表）。
  Widget _deskNode(int profileId) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final node = context.select<HomeProxiesCubit, ClientGroupItem?>((c) => c.state.selectedGroupItem);
    final mode = context.select<VpnBloc, String?>((b) => b.state.clashMode?.currentMode);
    final direct = isDirectMode(mode);
    // 刚连上的头一两秒内核还没报出当前节点：先写上次用的那个
    final pendingName = !direct && node == null && _justConnected
        ? SettingsStorage.instance.lastUsedFor(profileId)?.node
        : null;
    final String name;
    var color = tone.ink;
    String? how;
    final entry = _watchEntry(profileId);
    if (direct) {
      name = l10n.directNoProxy;
      color = tone.mut;
    } else if (node != null || pendingName != null) {
      name = node?.tag ?? pendingName!;
      final homeGroupTag = context.read<HomeProxiesCubit>().state.defaultGroup;
      // 这个节点是怎么选出来的：经过了嵌套的组，或者默认组自己就是自动选择。直接手动选的不写
      final route = context.select<HomeProxiesCubit, (String, bool)?>((c) {
        final chain = c.state.outboundGroups;
        if (chain.isEmpty) return null;
        return (chain.last.tag, chain.last.type == OutboundType.urltest);
      });
      final defaultAuto = route != null || homeGroupTag == null
          ? false
          : context.select<SubscriptionItemCubit, bool>(
              (c) =>
                  c.state.items[profileId]?.singBox?.outbounds.any(
                    (o) => o.tag == homeGroupTag && o.type == OutboundType.urltest,
                  ) ??
                  false,
            );
      how = route != null
          ? (route.$2 ? l10n.viaAuto(route.$1) : l10n.viaGroup(route.$1))
          : defaultAuto
          ? l10n.viaAuto(homeGroupTag)
          : null;
    } else {
      // 连着但内核没有报节点（配置里没有代理组）
      name = '--';
      color = tone.mut;
    }
    // 逐个测速时当前节点没有测通。下面列的是默认组：在它里面换不到别的节点时，不说换节点
    final String? timeoutText;
    if (direct || node == null || !latencyVerdicts.nodeFailed(node.tag, urlTestTime: node.urlTestTime)) {
      timeoutText = null;
    } else {
      final below = context.read<GroupCubit>().state.groups.firstOrNull;
      timeoutText = below != null && _canSwitchNode(below, node.tag) ? l10n.nodeTimedOutPickBelow : l10n.latencyTimeout;
    }
    // 订阅：名字、剩余流量、到期。订阅没有提供流量和到期信息时只写名字
    final profile = entry?.profile;
    final sub = entry == null || profile == null
        ? null
        : summarizeSubscription(
            usedBytes: entry.usedData,
            totalBytes: entry.totalData,
            expireAt: expiryDate(profile.expireAt),
            now: HomePageMobile.clock(),
          );
    final left = switch (sub?.traffic) {
      TrafficKind.remaining => l10n.remainingShort('${sub!.trafficNumber} ${sub.trafficUnit}'),
      // 这一行窄：用完写短的说法，不带总量
      TrafficKind.exhausted => l10n.dataUsedUp,
      _ => null,
    };
    final due = switch (sub?.expiry) {
      ExpiryKind.days => l10n.expiresInDays(sub!.days),
      ExpiryKind.today => l10n.expiresToday,
      ExpiryKind.expired => l10n.expiredWord,
      _ => null,
    };
    final parts = splitNodeName(name);
    final (flag, title) = splitFlag(parts.primary);
    final under = [?how, ?parts.secondary].join(' · ');
    final quiet = TextStyle(fontSize: 13, color: tone.mut, height: 1.35);
    // 直连时流量不走代理，不写「已连接」
    final stateWord = direct ? l10n.connectedDirect : l10n.connected;
    final state = Text(
      stateWord,
      key: const ValueKey('home-state'),
      maxLines: 1,
      style: quiet.copyWith(color: DesktopTone.of(context).accent, fontWeight: FontWeight.w700),
    );
    // 测速超时写在「已连接」的后面，不另起一行：下面就是节点列表，它不能在人要点的时候移动
    Widget firstLine(List<Widget> rest) => Row(
      children: [
        state,
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                if (timeoutText != null) ...[
                  const SizedBox(width: 10),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: math.max(0, box.maxWidth * (rest.isEmpty ? 1 : 0.7) - 10)),
                    child: Text(
                      timeoutText,
                      key: const ValueKey('home-node-timeout'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: quiet.copyWith(color: tone.bad, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
                ...rest,
              ],
            ),
          ),
        ),
      ],
    );
    Widget dot() => Text(' · ', style: quiet);
    // 订阅那一行的整句：哪一段被截断，鼠标停上去都看到这一句
    final subLine = [profile?.name, left, due].nonNulls.join(' · ');
    final subName = profile == null
        ? null
        : Flexible(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 10),
              child: FullTextTip(
                message: subLine,
                child: Text(
                  profile.name,
                  key: const ValueKey('home-sub-name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: quiet,
                ),
              ),
            ),
          );
    List<Widget> usage({required bool flexible}) {
      Widget part(String text, bool alarm) {
        final label = FullTextTip(
          message: subLine,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: quiet.copyWith(color: alarm ? tone.bad : null),
          ),
        );
        return flexible ? Flexible(child: label) : label;
      }

      return [
        if (left != null) part(left, sub!.trafficAlarm),
        if (left != null && due != null) dot(),
        if (due != null) part(due, sub!.expiryAlarm),
      ];
    }

    return KeyedSubtree(
      key: const ValueKey('home-node'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            container: true,
            // 看得见的都读得到：状态、节点名（含「|」后面的部分）、怎么选出来的、订阅。
            // 订阅更新失败那一行在这一句的外面：它里面有「重试」，要能单独走到
            label: [
              stateWord,
              name == '--' ? null : spokenNodeName(name, l10n.a11ySeparator),
              ?timeoutText,
              ?how,
              profile?.name,
              ?left,
              ?due,
            ].nonNulls.join(l10n.a11ySeparator),
            child: ExcludeSemantics(
              child: Row(
                children: [
                  if (flag != null)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 14),
                      // 是一张图，不跟着系统文字放大
                      child: FlagBadge(
                        flag,
                        key: const ValueKey('home-node-flag'),
                        textScaler: TextScaler.noScaling,
                        fontSize: 44,
                        height: 1.1,
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // 在下面的列表里换了节点：这一行原位淡一下换成新的（见 ContentSwap），不移动
                        ContentSwap(
                          id: '$title\n$under',
                          child: FullTextTip(
                            message: [displayNodeName(name), ?how].join(' · '),
                            child: Text.rich(
                              TextSpan(
                                text: title,
                                children: [
                                  if (under.isNotEmpty)
                                    TextSpan(
                                      text: '  $under',
                                      style: quiet.copyWith(fontWeight: AppType.medium),
                                    ),
                                ],
                              ),
                              key: const ValueKey('home-node-name'),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              // 每一行固定一样高：汉字和拉丁字母混在一行时会高出 2，换节点、切到直连时下面整块会动
                              strutStyle: const StrutStyle(fontSize: 24, height: 1.2, forceStrutHeight: true),
                              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: color, height: 1.2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        LayoutBuilder(
                          key: const ValueKey('home-sub-line'),
                          builder: (context, box) {
                            final more = left != null || due != null;
                            // 一行排不下时流量和到期自己占一行；按宽度定，和有没有超时提示无关
                            if (more && box.maxWidth < scaledExtent(context, 340)) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  firstLine([?subName]),
                                  // 一行写不下时到期写到下一行，不截断
                                  Wrap(children: usage(flexible: false)),
                                ],
                              );
                            }
                            return firstLine([
                              ?subName,
                              // 流量和到期按自己的宽度排，订阅名用剩下的；有超时提示时一起让
                              if (more) dot(),
                              ...usage(flexible: timeoutText != null),
                            ]);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          // 当前订阅更新失败要在主页看得到：自己占一行（和上面一行挤在一起时，窄窗口放不下）
          if (profile != null && _syncFailedShown(entry))
            Padding(
              key: const ValueKey('home-sub-failed'),
              padding: const EdgeInsets.only(top: 3),
              child: _SubSyncFailed(
                profileId: profileId,
                failure: entry?.failure,
                nodes: _failedNames(entry),
                busy: entry?.syncStatus == SyncStatus.loading,
                color: tone.mut,
              ),
            ),
        ],
      ),
    );
  }

  /// 启动时没有检测到系统服务：问装不装（见 [showServiceInstallDialog]）。
  void _showNotInstalledDialog() {
    showServiceInstallDialog(context, install: context.read<WindowsServiceCubit>().install);
  }

  // —— 页头：品牌、状态、读数。都是文字，不能点 ——

  Widget _buildHeader(ConnectionPhase phase) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final direct = isDirectMode(context.select<VpnBloc, String?>((b) => b.state.clashMode?.currentMode));
    final word = switch (phase) {
      ConnectionPhase.idle => l10n.notConnected,
      ConnectionPhase.connecting => l10n.connecting,
      ConnectionPhase.connected => direct ? l10n.connectedDirect : l10n.connected,
      ConnectionPhase.disconnecting => l10n.disconnecting,
      ConnectionPhase.failed => l10n.connectFailed,
    };
    return SizedBox(
      height: 44,
      // 状态词最宽到「这一行减去图标和缝」：再宽就整体缩小，不把这一行撑破
      // （显示大小调到最大、字号 2 倍、英文的长词同时出现时）
      child: LayoutBuilder(
        builder: (_, box) => Row(
        children: [
          const SizedBox(width: 2),
          SvgPicture.asset(
            'assets/images/logo.svg',
            width: 22,
            height: 22,
            colorFilter: ColorFilter.mode(tone.sel, BlendMode.srcIn),
            // 装饰：读屏不停在一张没有名字的图上
            excludeFromSemantics: true,
          ),
          const SizedBox(width: 8),
          // 字号放得很大、状态词又长（英文）时，应用名让出地方并截断；状态词必须完整
          // 先整行缩小一点（不低于八五成），还放不下才截断
          Expanded(
            child: LayoutBuilder(
              builder: (context, name) {
                final (style, _) = fitLineStyle(
                  context,
                  l10n.appTitle,
                  TextStyle(fontSize: AppType.s16, fontWeight: FontWeight.w700, color: tone.ink),
                  name.maxWidth,
                );
                return Text(l10n.appTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
              },
            ),
          ),
          const SizedBox(width: 8),
          Semantics(
            // 手机主框架里，阶段变化由 PhaseAnnouncer 在每一页播报；这里再报就读两遍。
            // 宽屏没有那一层，仍由这里播报
            liveRegion: !MobileShellScope.has(context),
            child: StatusWord(
              word: word,
              failed: phase == ConnectionPhase.failed,
              maxWidth: math.max(0.0, box.maxWidth - 42),
            ),
          ),
          const SizedBox(width: 2),
        ],
      ),
      ),
    );
  }

  /// [width]：这一行实际多宽。不给就按屏幕宽算（手机上这一行就是屏幕那么宽）。
  /// [bare]：不写前面的「出口」两个字（电脑上由外面写）。
  /// [tight]：只占内容那么宽（电脑上它靠右排在一排的末尾）。
  /// [speed]：右边写不写网速（电脑上网速另有一块）。
  Widget _buildStrip(
    ConnectionPhase phase,
    HomeConnectState ipState, {
    double? width,
    bool bare = false,
    bool speed = true,
    bool tight = false,
  }) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final busy =
        phase == ConnectionPhase.connecting ||
        phase == ConnectionPhase.disconnecting;
    // 出口 IP 是隐私：遮蔽以后截图分享不用再打码。这个选择会记住
    final hideIp = SettingsStorage().hideExitIp;
    final failed = !ipState.isLoading && ipState.error != null;
    final loading = ipState.isLoading || busy;
    final ip = ipState.ipInfo;
    final chip = exitIpChip(
      hidden: hideIp,
      loading: loading,
      failed: failed,
      flag: ip?.flag?.toString(),
      ip: ip?.ip,
      lastShown: _lastIpText,
      hiddenLabel: l10n.exitIpHidden,
      failedLabel: l10n.ipUnavailable,
    );
    final ipText = chip.text;
    // 记下这一次真正显示出来的地址：下次加载时继续写它（变淡），胶囊不变窄
    if (!hideIp && !loading && !failed && ip?.ip != null) _lastIpText = ipText;
    final small = TextStyle(
      fontSize: 11,
      color: tone.mut,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    // 读数类胶囊的字（11 号 600）：出口 IP 胶囊里的内容不是一个词，直接取这一档的样式
    final strong = CapsuleLabel.styleOf(
      CapsuleSize.readout,
      tone.ink,
    ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    // 字号调大以后地址和网速一行放不下：网速换到下一行，两样都写全、都跟着字号放大
    final stacked = speed && !tight && largeTextOf(context);
    // 网速分两行，用 10 号；单独一行时地方够，用 11 号
    final speedSmall = small.copyWith(fontSize: stacked ? 11 : 10);
    final speedStrong = strong.copyWith(fontSize: stacked ? 11 : 10);
    // 右键菜单：复制地址（左键是遮蔽 / 显示）；遮蔽着、还没取到时没有菜单
    final menu = [
      if (isDesktopPlatform && !(hideIp || loading || failed) && (ipState.ipInfo?.ip ?? '').isNotEmpty)
        ContextMenuItem(label: l10n.copyAddress, onSelected: () => copyText(context, ipState.ipInfo!.ip)),
    ];
    final rowWidth = width ?? MediaQuery.sizeOf(context).width.clamp(0, 600);
    // 字再大一些时，前面的「出口 IP」也让出地方，地址才写得全（地址本身看得出是什么；写着「已隐藏」
    // 「未取到」时留着）
    final label = !bare && !(stacked && MediaQuery.textScalerOf(context).scale(10) > 16 && !hideIp && !failed);
    final line = SizedBox(
      // 这一行的高度就是刷新键可点的高度
      height: pointerExtent(48),
      child: Row(
        // [tight]：只占内容那么宽（电脑上它靠右排在一排的末尾）
        mainAxisSize: tight ? MainAxisSize.min : MainAxisSize.max,
        children: [
          if (label) ...[
          const SizedBox(width: 2),
          // 「出口 IP」并进胶囊的读屏名称里，不单独读一次
          // 屏窄又放大了字号时它让出地方：地址本身看得出是什么
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: rowWidth * 0.22),
            child: ExcludeSemantics(
              child: Text('${l10n.exitIpShort} ', maxLines: 1, overflow: TextOverflow.ellipsis, style: small),
            ),
          ),
          ],
          // 出口 IP 是一块小胶囊：点它遮蔽，再点显示。被遮蔽的是地址，所以直接点地址，
          // 不另外放一颗键。有底色表示能点；里面的小眼睛说明点了会怎样。
          // 最多占半行（IPv6 很长），右边的网速或提示靠右。网速在下一行时，这一行剩下的都给它
          Flexible(flex: stacked ? 1 : 0, child: ContextMenuRegion(
            items: menu,
            child: Capsule(
            key: const ValueKey('exit-ip-chip'),
            // 读数类：看得见的胶囊高 26（系统字号调大时跟着长高），可点的高度 48
            size: CapsuleSize.readout,
            maxWidth: stacked ? null : rowWidth * 0.46,
            padding: const EdgeInsets.only(left: 9, right: 8),
            color: isDesktopPlatform ? DesktopLook.fill(tone) : tone.card,
            // 读屏：名称说内容，点按提示说动作
            semanticLabel: exitIpSpoken(
              l10n,
              hidden: hideIp,
              loading: loading,
              failed: failed,
              flag: ipState.ipInfo?.flag?.toString(),
              ip: ipState.ipInfo?.ip,
            ),
            tapHint: hideIp ? l10n.showExitIp : l10n.hideExitIp,
            customSemanticsActions: contextMenuSemanticsActions(menu),
            onTap: () {
              setState(() => SettingsStorage().hideExitIp = !hideIp);
              // 画面上是文字和小眼睛换了；读屏对已聚焦节点的名称变化不一定重读，播报一句
              SemanticsService.sendAnnouncement(
                View.of(context),
                hideIp ? l10n.a11yExitIpShown : l10n.a11yExitIpHidden,
                Directionality.of(context),
              );
            },
            child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: AnimatedOpacity(
                      // 加载时地址变淡；遮蔽时写的是「已隐藏」，不跟着变淡
                      opacity: chip.dim ? 0.3 : 1,
                      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
                      // 很长的 IPv6 地址在胶囊里写不全：鼠标停上去看完整地址
                      child: FullTextTip(
                        message: ipText,
                        // 「已隐藏」「未取到」是汉字：墨迹挪到胶囊正中（地址是数字，不动）
                        child: CjkLift(
                          text: ipText,
                          fontSize: AppType.s11,
                          child: Text(
                            ipText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            // 查不到时写灰色的小字「未取到」。遮蔽时写的是「已隐藏」，样式不跟着变
                            style: failed && !hideIp ? small : strong,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 5),
                  // 眼睛睁着是「正在显示」，划掉是「已遮蔽」
                  Icon(hideIp ? CsIcons.visibilityOff : CsIcons.visibility, size: 14, color: tone.mut),
                ],
            ),
          ),
          )),
          // 鼠标操作的平台上圆在可点的那一格里靠右，左边已经空出 8
          if (!isDesktopPlatform) const SizedBox(width: 4),
          _MiniButton(
            icon: CsIcons.refresh,
            tooltip: l10n.refreshIp,
            // 获取出口 IP 期间图标转。转着的时候也能点：放弃这一次，重新取
            // （请求有超时，最多转十来秒；查不到就停下，写「未取到」）
            spinning: ipState.isLoading,
            onTap: () => context.read<HomeConnectCubit>().refresh(),
          ),

          if (!tight && !stacked) ...[
          const SizedBox(width: 8),
          // 右边：已连接是网速，其余空着（连接失败的原因写在电源键上方，见 PowerHint）。换的时候淡入淡出，
          // 和页头的状态词同一拍
          Expanded(
            child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
              layoutBuilder: (current, previous) =>
                  Stack(alignment: Alignment.centerRight, children: [...previous, ?current]),
              child: switch (phase) {
                // 缩放按最宽的写法定一次：数字变长变短时字的大小不变（真机上原来忽大忽小）
                ConnectionPhase.connected when speed => SteadyFit(
                  key: const ValueKey('strip-speed'),
                  widest: speedLines(speedSmall, speedStrong, _widestSpeed, _widestSpeed),
                  // 网速每秒换一次：自己一个重画范围，不带着整页（外面还有一层整页的遮罩）重画
                  child: RepaintBoundary(child: _SpeedText(style: speedSmall, strong: speedStrong)),
                ),
                _ => const SizedBox.shrink(key: ValueKey('strip-empty')),
              },
            ),
          ),
          const SizedBox(width: 2),
          ],
        ],
      ),
    );
    if (!stacked) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line,
        // 没连上时没有这一行，不留空的；连上时和下面的几块一起展开
        Unfold(
          open: phase == ConnectionPhase.connected,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 10),
            child: SteadyFit(
              alignment: Alignment.centerLeft,
              widest: speedLines(speedSmall, speedStrong, _widestSpeed, _widestSpeed, inline: true),
              child: RepaintBoundary(child: _SpeedText(style: speedSmall, strong: speedStrong, inline: true)),
            ),
          ),
        ),
      ],
    );
  }

  // —— 拼块 ——

  SubscriptionItemEntry? _watchEntry(int profileId) {
    final entry = context.select<SubscriptionItemCubit, SubscriptionItemEntry?>(
      (cubit) => cubit.state.items[profileId],
    );
    if (entry == null || entry.isLoading || entry.profile == null) {
      // 未加载 / 加载中：触发懒加载（与 SubscriptionItem 的做法一致）
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.read<SubscriptionItemCubit>().ensureLoaded(profileId);
        }
      });
      return null;
    }
    return entry;
  }

  Widget _buildSubscription(int profileId) {
    final tone = AppTone.of(context);
    final entry = _watchEntry(profileId);
    final profile = entry?.profile;
    // 节点那一块在不在，决定这一块的下圆角：跟着节点和模式一起重建
    context.select<HomeProxiesCubit, String?>(
      (c) => c.state.selectedGroupItem?.tag,
    );
    context.select<VpnBloc, String?>((b) => b.state.clashMode?.currentMode);
    final hasNode = _nodeShown(profileId);
    final noteBelow = entry?.syncStatus == SyncStatus.error && syncFailureWraps(entry?.failure);
    return Tile(
      key: const ValueKey('subscription-tile'),
      radius: tileRadius(index: 0, count: 2, joinBottom: hasNode).copyWith(
        bottomLeft: Radius.circular(hasNode ? Tiles.inner : Tiles.outer),
        bottomRight: Radius.circular(hasNode ? Tiles.inner : Tiles.outer),
      ),
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 16),
      onTap: () => context.go(AppRouter.subs),
      // 读屏：整块读成一句话；更新失败时播报一次
      child: Semantics(
        label: subscriptionSpoken(
          S.of(context),
          name: profile?.name ?? S.of(context).subscriptions,
          sync: entry?.syncStatus,
          // 看得见的那行「更新失败：原因」不进读屏（整块读成这一句），所以原因要带在这里
          failure: entry?.failure,
          failureNodes: _failedNames(entry),
          summary: entry != null && profile != null
              ? summarizeSubscription(
                  usedBytes: entry.usedData,
                  totalBytes: entry.totalData,
                  expireAt: expiryDate(profile.expireAt),
                  now: HomePageMobile.clock(),
                )
              : null,
        ),
        liveRegion: entry?.syncStatus == SyncStatus.error,
        child: ExcludeSemantics(
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  profile?.name ?? S.of(context).subscriptions,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: tone.ink,
                  ),
                ),
              ),
              // 当前订阅更新失败要在主页看得到；点这一块去订阅页处理
              // 带上原因（「更新失败：超时」）。最宽给到 170，订阅名很长时名字让出地方
              // 要写全的那几类句子长，在下面自己占一行
              if (!noteBelow)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: SyncNote(status: entry?.syncStatus, failure: entry?.failure, nodes: _failedNames(entry)),
                ),
              const SizedBox(width: 4),
              Icon(CsIcons.chevronRight, size: 20, color: tone.mut),
            ],
          ),
          if (noteBelow)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: SyncNote(status: entry?.syncStatus, failure: entry?.failure, nodes: _failedNames(entry)),
            ),
          const SizedBox(height: 6),
          if (entry != null && profile != null)
            SubscriptionReadout(
              summary: summarizeSubscription(
                usedBytes: entry.usedData,
                totalBytes: entry.totalData,
                expireAt: expiryDate(profile.expireAt),
                now: HomePageMobile.clock(),
              ),
            )
          else
            const SizedBox(height: 62),
        ],
      ),
        ),
      ),
    );
  }

  /// 订阅块下面是不是紧跟着节点那一块（决定订阅块的下圆角）。
  /// 未连接时要有「上次用的节点」可写才有；连着的时候一定显示节点那一块。
  bool _nodeShown(int profileId) {
    final vpn = context.read<VpnBloc>().state;
    if (vpn.proxyState is! ProxyStarted) {
      return SettingsStorage.instance.lastUsedFor(profileId) != null;
    }
    // 连着但还没拿到节点（刚连上、block 模式）：不显示，不拿上次的节点充数
    return isDirectMode(vpn.clashMode?.currentMode) ||
        context.read<HomeProxiesCubit>().state.selectedGroupItem != null;
  }

  /// 节点那一块：连接前后是同一块，只换内容。
  Widget _buildNode(bool connected, int profileId) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final node = context.select<HomeProxiesCubit, ClientGroupItem?>(
      (c) => c.state.selectedGroupItem,
    );
    final mode = context.select<VpnBloc, String?>(
      (b) => b.state.clashMode?.currentMode,
    );
    final direct = isDirectMode(mode);
    final last = SettingsStorage.instance.lastUsedFor(profileId);
    // 刚连上的头一两秒内核还没报出当前节点。这时先写上次用的那个节点，
    // 不让这一块整块消失再出现。过了这段时间还没有节点（配置里没有代理组），才不显示
    final pendingName = connected && !direct && node == null && _justConnected ? last?.node : null;
    if (connected
        ? !(direct || node != null || pendingName != null)
        : last == null) {
      return const SizedBox.shrink();
    }

    // 当前节点测过但失败了，写「超时」：逐个测速时它测不通，或者在主页点过整组测速、
    // 内核的超时过了还没有结果。测不通时内核可能还留着上一次的延迟，不用它
    // 平板上整组测速是在旁边节点那一栏点的，记在那个代理组自己的名下
    final paneGroup = touchShellOf(context) ? _paneGroup(profileId) : null;
    final nodeTimedOut = node != null &&
        [
          homeLatencyKey(context.read<HomeProxiesCubit>().getSelectedGroup()),
          ?paneGroup,
        ].any((key) => latencyVerdicts.timedOut(key, urlTestTime: node.urlTestTime, node: node.tag));
    // 逐个测速时它没有测通，点这一块去换节点：打开当前节点经过的、离它最近的一个能换到别的节点的组。
    // 一个都没有、或者「超时」只是整组测速按时间估的，就不说换节点，右边照样写「超时」
    final pickGroup = node != null && latencyVerdicts.nodeFailed(node.tag, urlTestTime: node.urlTestTime)
        ? context.read<GroupCubit>().state.groups.where((g) => _canSwitchNode(g, node.tag)).lastOrNull?.tag
        : null;
    final nodeTested = nodeTimedOut || (node != null && node.urlTestTime != 0);
    final nodeDelay = nodeTimedOut ? 0 : node?.urlTestDelay ?? 0;
    final Widget body;
    // 读屏名称：小字、节点名、延迟，连成一句
    final String spoken;
    if (connected && direct) {
      spoken = '${l10n.selectedProxy}${l10n.a11ySeparator}${l10n.directNoProxy}';
      body = Row(
        key: const ValueKey('node-direct'),
        children: [
          Expanded(
            child: _nodeText(
              l10n.selectedProxy,
              l10n.directNoProxy,
              null,
              tone.mut,
            ),
          ),
          Icon(CsIcons.chevronRight, size: 20, color: tone.mut),
        ],
      );
    } else if (connected && (node != null || pendingName != null)) {
      // 有能换到别的节点的组时（见 pickGroup），小字换成这一句，说明这一块点了能换节点。
      // 和原来同在一行，下面的内容不动
      final caption = pickGroup != null ? l10n.nodeTimedOutTap : l10n.selectedProxy;
      spoken = [
        caption,
        spokenNodeName(node?.tag ?? pendingName!, l10n.a11ySeparator),
        spokenLatency(l10n, delay: nodeDelay, tested: nodeTested),
      ].join(l10n.a11ySeparator);
      body = Row(
        key: const ValueKey('node-on'),
        children: [
          Expanded(
            child: _nodeText(
              caption,
              node?.tag ?? pendingName!,
              null,
              tone.ink,
              captionColor: pickGroup != null ? tone.bad : null,
            ),
          ),
          const SizedBox(width: 8),
          LatencyText(
            delay: nodeDelay,
            tested: nodeTested,
            size: 20,
          ),
          const SizedBox(width: 4),
          Icon(CsIcons.chevronRight, size: 20, color: tone.mut),
        ],
      );
    } else {
      // 上次最后用的是直连：写直连，不写节点和代理组
      final lastDirect = isDirectMode(last?.mode);
      final lastName = lastDirect ? l10n.directNoProxy : last?.node;
      final where = lastDirect
          ? ''
          : [
              if (last?.group != null) last!.group!,
              if (last?.mode != null) clashModeLabel(l10n, last!.mode!),
            ].join(' · ');
      // 怎么连（「按右下角的电源键连接」）不写在这一块里：这一块能点，那句话只是说明。
      // 它写在页面的底板上、电源键的正上方（主框架的 PowerHint）
      spoken = [
        l10n.willUse,
        ?switch (lastName) {
          final n? => lastDirect ? n : spokenNodeName(n, l10n.a11ySeparator),
          null => null,
        },
        if (where.isNotEmpty) where,
      ].join(l10n.a11ySeparator);
      body = Row(
        key: const ValueKey('node-off'),
        children: [
          Expanded(
            child: _nodeText(
              l10n.willUse,
              lastName ?? '--',
              where.isEmpty ? null : where,
              tone.mut,
            ),
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: Tiles.gap),
      child: Tile(
        key: const ValueKey('node-tile'),
        // 大圆角在连上以后交给新的最下面一行
        radius: BorderRadius.vertical(
          top: const Radius.circular(Tiles.inner),
          bottom: Radius.circular(connected ? Tiles.inner : Tiles.outer),
        ),
        padding: const EdgeInsets.fromLTRB(18, 11, 12, 12),
        minHeight: 64,
        semanticLabel: spoken,
        // 未连接时它不是开关：点它，电源键鼓一下，告诉人开关在哪里
        onTap: connected
            ? () {
                // 节点页打开主页选的那个代理组，不是总停在第一个。传的是代理组的名字
                // （节点页只认代理组）：当前节点直接挂在默认组下时，就是默认组
                proxiesFocusGroup.value = pickGroup ?? context.read<HomeProxiesCubit>().getSelectedGroup();
                context.go(AppRouter.proxies);
              }
            : () => hintPower(context, l10n.tapPowerHint),
        // 连上和断开时这一块里的内容换了，高度也跟着变：高度平滑过渡，不跳一下。
        // 断开时用和下面收起同一条曲线、同一个时长：这一块变高和下面收起同步，
        // 下面那两行就只往上走，不会先被推下去再收上来
        child: AnimatedSize(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : (connected ? Motion.unfold : Motion.fold),
          curve: connected ? Motion.slide : Motion.depart,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: Motion.fade,
            // 新旧内容都顶着左上角、原位交叠过渡。两种状态下节点名在同一个位置，
            // 所以名字看起来是不动的，只有上面的小字和右边的延迟在换。
            // 默认是居中叠放：两块高度不同时，矮的那块会被挤下去半截
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topLeft,
              children: [...previous, ?current],
            ),
            child: body,
          ),
        ),
      ),
    );
  }

  Widget _nodeText(
    String caption,
    String name,
    String? secondary,
    Color color, {
    Color? captionColor,
  }) {
    final tone = AppTone.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 只占一行：小字换成更长的提示时，这一块不变高
        Text(
          caption,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 11, color: captionColor ?? tone.mut),
        ),
        NodeLabel(name: name, secondary: secondary, color: color),
      ],
    );
  }

  /// 连上以后，代理组和出站模式两行从节点那一块的下沿滑出来；断开时沿原路收回。
  /// [withGroups] 为假时只有出站模式（节点已经铺开在旁边，不用再点开代理组）。
  Widget _buildUnfold({bool withGroups = true}) {
    return AnimatedBuilder(
      animation: _unfoldT,
      builder: (context, child) {
        if (_unfold.value == 0) return const SizedBox.shrink();
        final t = _unfoldT.value;
        // 收起时内容在最后一段淡出，在收到底之前就已经看不见，不留一两个像素的残条。
        // 展开时不淡入：内容是整块滑出来的
        final folding = _unfold.status == AnimationStatus.reverse;
        // 前一大半内容跟着往上收、保持不透明；最后一段（高度剩不到六成）才淡出
        final opacity = folding ? (t / 0.6).clamp(0.0, 1.0) : 1.0;
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(Tiles.outer),
          ),
          child: Align(
            alignment: Alignment.topCenter,
            heightFactor: t,
            child: Transform.translate(
              offset: Offset(0, -14 * (1 - t)),
              // 收起的这一小段只留画面：这些操作已经失效（连接在断开），不让点到，
              // 读屏和键盘焦点也不停在上面
              child: Opacity(
                opacity: opacity,
                child: IgnorePointer(
                  key: const ValueKey('unfold-guard'),
                  ignoring: folding,
                  child: ExcludeFocus(
                    excluding: folding,
                    child: ExcludeSemantics(excluding: folding, child: child),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.only(top: Tiles.gap),
        child: !withGroups
            ? const ClashModeSwitch()
            :
        // 代理组的状态（延迟刷新时也会变）只有这两行用：它变了只重建这里，不带着整页。
        // 选项和选中值每次只算一遍，两行共用
        BlocBuilder<HomeProxiesCubit, HomeProxiesState>(
          builder: (context, state) {
            final view = _groupView(state);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KeyedSubtree(key: _groupRowKey, child: _buildGroupRow(state, view)),
                _buildGroupPicker(view),
                // 代理组那一行不显示时（直连等），不留两道缝
                if (view.$1.isNotEmpty) const SizedBox(height: Tiles.gap),
                const ClashModeSwitch(),
              ],
            );
          },
        ),
      ),
    );
  }

  List<GroupOption> _groupOptions(HomeProxiesState state) {
    // 先按名字建一张表：出站多、代理组也多时，不为每一项把全部代理组扫一遍
    final selectedOf = <String, String>{};
    for (final g in context.read<GroupCubit>().state.groups) {
      selectedOf.putIfAbsent(g.tag, () => g.selected);
    }
    return [
      for (final item in state.groupMembers)
        GroupOption(
          tag: item.tag,
          label: item.groupOutbounds?.isNotEmpty == true
              ? '${item.tag} (${item.groupOutbounds!.length})'
              : item.tag,
          current: selectedOf[item.tag],
          isGroup: item.type == OutboundType.selector || item.type == OutboundType.urltest,
        ),
    ];
  }

  /// 最后一次有内容的代理组选项和选中值。断开的那一刻内核把代理组清空，这时这一组正在
  /// 收起：继续画最后一次的内容，收起动画才有东西可收。
  List<GroupOption> _lastOptions = const [];
  String? _lastGroupValue;

  /// 代理组选项和选中值：有就用现在的并记下来；清空了而且还在收起，就用记下的。
  (List<GroupOption>, String?) _groupView(HomeProxiesState state) {
    final options = _groupOptions(state);
    final value = context.read<HomeProxiesCubit>().getSelectedMember();
    if (options.isNotEmpty) {
      _lastOptions = options;
      _lastGroupValue = value;
      return (options, value);
    }
    final folding = context.read<VpnBloc>().state.proxyState is! ProxyStarted && _unfold.value > 0;
    return folding ? (_lastOptions, _lastGroupValue) : (options, value);
  }

  Widget _buildGroupRow(HomeProxiesState state, (List<GroupOption>, String?) view) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final cubit = context.read<HomeProxiesCubit>();
    final (options, value) = view;
    final current = options.where((o) => o.tag == value).firstOrNull;
    final groupTag = cubit.getSelectedGroup();
    // 断开后收起的那一小段时间里状态已经清空：名字用最后一次拿到的
    final liveName = state.defaultGroup;
    if (liveName != null && liveName.isNotEmpty) _lastGroupName = liveName;
    final groupName = _lastGroupName;
    final nodeCount = options.where((o) => !o.isGroup).length;
    // 字号调大以后一行写不下名字：折到第二行，不截断
    final large = largeTextOf(context);
    const inner = BorderRadius.all(Radius.circular(Tiles.inner));
    // 直连、block、刚连上还没拿到代理组：这一行没有东西可选，不显示
    if (options.isEmpty) return const SizedBox.shrink();
    // 两块等高：测速那一块跟着代理组那一块的高度走，不比它矮一截
    return IntrinsicHeight(
      child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Tile(
            key: const ValueKey('group-tile'),
            expanded: _groupOpen,
            radius: inner,
            padding: const EdgeInsets.fromLTRB(18, 9, 12, 10),
            onTap: options.isEmpty
                ? null
                : () => _setGroupOpen(!_groupOpen),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 小字写这个选择器在订阅里的名字（和节点页第一个标签一样），不写笼统的
                      // 「代理组」：它里面不都是组，也有单个节点。拿不到名字时才退回「代理组」
                      if (groupName == null || large)
                        Text(
                          groupName == null
                              ? l10n.proxyGroupCount(options.length)
                              : groupNameWithCount(l10n, groupName, nodes: nodeCount, total: options.length),
                          maxLines: large ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: tone.mut),
                        )
                      else
                        // 名字很长时截断的是名字，「· N 个节点」留在后面。读屏仍读成一句
                        Semantics(
                          label: groupNameWithCount(l10n, groupName, nodes: nodeCount, total: options.length),
                          excludeSemantics: true,
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  groupName,
                                  key: const ValueKey('proxy-group-name'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, color: tone.mut),
                                ),
                              ),
                              Text(
                                groupNameWithCount(l10n, '', nodes: nodeCount, total: options.length),
                                key: const ValueKey('proxy-group-count'),
                                maxLines: 1,
                                style: TextStyle(fontSize: 11, color: tone.mut),
                              ),
                            ],
                          ),
                        ),
                      Text(
                        current?.label ?? value ?? '--',
                        maxLines: large ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: tone.ink,
                        ),
                      ),
                    ],
                  ),
                ),
                // 箭头和展开区用同一个进度：一起转、一起收
                RotationTransition(
                  turns: Tween(begin: 0.0, end: 0.5).animate(_groupT),
                  child: Icon(CsIcons.expandMore, size: 22, color: tone.mut),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: Tiles.gap),
        SizedBox(
          width: 64,
          child: Tile(
            key: const ValueKey('test-tile'),
            button: true,
            radius: inner,
            padding: EdgeInsets.zero,
            semanticLabel: l10n.testLatency,
            onTap: groupTag?.isNotEmpty != true
                ? null
                : () {
                    final key = homeLatencyKey(groupTag);
                    // 嵌套分组的成员也会被测到：按配置里全部出站数估，宁可估多
                    final nodeCount = context.read<HomeProxiesCubit>().state.allOutbounds.length;
                    // 上一次的整组估算撤下；这一次只有真的退回整组测速时才登记，从那一刻起算
                    latencyVerdicts.clearTested(key);
                    // 带侧栏的框架里，「当前节点」也看节点列表记的那一份：一起撤下
                    if (touchShellOf(context)) {
                      final pane = _paneGroupIn(
                        context.read<SubscriptionItemCubit>().state,
                        context.read<ProfileCubit>().state.profileId,
                      );
                      for (final group in {groupTag!, ?pane}) {
                        latencyVerdicts.clearTested(group);
                      }
                    }
                    context.read<GroupCubit>().testGroup(
                      groupTag: groupTag,
                      onFallback: () => latencyVerdicts.markTested(key, nodeCount: nodeCount),
                    );
                    markLatencyTesting();
                    // 看得见的反馈是图标摆一下、数字变淡；读屏收不到，播报一句
                    SemanticsService.sendAnnouncement(View.of(context), l10n.a11yLatencyTesting, Directionality.of(context));
                  },
            // 图标在上、字在下：只有一个图标的话要点过才知道它是测速
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SweepIcon(icon: CsIcons.speed, size: 22, color: tone.ink),
                const SizedBox(height: 1),
                ExcludeSemantics(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    // 块宽固定 64：字多的语言、字号调大时整行缩小，不折行、不把这一行撑高
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        l10n.speedTestShort,
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w600, color: tone.ink),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      ),
    );
  }

  /// 展开的列表里每一项的延迟，和节点页的双列同一个算法：分组自己没有测速记录时用它落到的节点的；
  /// 测不通的写「超时」。断开的那一刻内核把代理组清空，收起的时候继续用最后一次的。
  Map<String, ({int delay, bool tested})> _memberLatency = const {};

  Map<String, ({int delay, bool tested})> _latencyOf(GroupState groups) {
    final cubit = context.read<HomeProxiesCubit>();
    final chain = {for (final g in groups.groups) g.tag: g};
    final home = chain[cubit.state.defaultGroup];
    if (home == null) return _memberLatency;
    // [groups] 里只有正在用的那条链上的组，没选中的分组落到哪个节点要看内核给的全部组
    final byTag = {for (final g in context.read<VpnBloc>().state.groups ?? const <ClientGroup>[]) g.tag: g, ...chain};
    // 整组测速按时间估的「超时」只对测的那一组算数。在节点页测的是这一组，对每一项都算；在主页测的是
    // 选中的那条链上最里面的一组：就是这一组时对每一项都算，是里面的一组时只对现在选中的那一项算
    final measured = cubit.getSelectedGroup();
    return _memberLatency = {
      for (final item in home.items ?? const <ClientGroupItem>[])
        item.tag: () {
          final (last, landed) = landedNodeOf(item.tag, byTag);
          final shown = latencyShownFor(item, landed);
          final timedOut = {
            home.tag,
            if (measured == home.tag || item.tag == home.selected) homeLatencyKey(measured),
          }.any(
            (key) => latencyVerdicts.timedOut(key, urlTestTime: shown.time, node: last),
          );
          return (delay: timedOut ? 0 : shown.delay, tested: timedOut || shown.time != 0);
        }(),
    };
  }

  /// 延迟变了只重建展开的列表；收着的时候不跟着变，展开那一下整块会重建。那时 builder 拿到的
  /// 仍是上一次重建时的状态（中间的都被 buildWhen 挡掉了），所以现读。
  Widget _buildGroupPicker((List<GroupOption>, String?) view) => BlocBuilder<GroupCubit, GroupState>(
    buildWhen: (_, _) => _groupOpen,
    builder: (context, _) => _buildPicker(view, _latencyOf(context.read<GroupCubit>().state)),
  );

  Widget _buildPicker((List<GroupOption>, String?) view, Map<String, ({int delay, bool tested})> latency) {
    final cubit = context.read<HomeProxiesCubit>();
    final (members, value) = view;
    final options = [for (final o in members) o.withLatency(latency[o.tag] ?? (delay: 0, tested: false))];
    final picker = HomeGroupPicker(
      open: _groupOpen,
      trim: _trimNow(options.length),
      options: options,
      selected: options.indexWhere((o) => o.tag == value),
      onSelect: (i) {
        cubit.changeOutbound(options[i].tag);
        // 深蓝滑过去以后停一下再收回
        _groupCloseTimer?.cancel();
        _groupCloseTimer = Timer(const Duration(milliseconds: 300), () {
          if (mounted) _setGroupOpen(false);
        });
      },
    );
    return PageStorage(bucket: _groupBucket, child: picker);
  }
}

/// 主页上要不要写「订阅上次更新失败」那一行：失败了，或者失败以后正在重试（重试的这几秒
/// 这一行留着，不先消失再出现）。
bool _syncFailedShown(SubscriptionItemEntry? entry) =>
    entry?.syncStatus == SyncStatus.error || (entry?.syncStatus == SyncStatus.loading && entry?.failure != null);

/// 主页上的失败原因里写的名字：只写代理组的（用户要去那里换节点），不写坏节点的，那些看订阅页。
List<String> _failedNames(SubscriptionItemEntry? entry) =>
    entry?.failure == SyncFailure.selectedNodeRejected ? entry!.failureNodes : const [];

/// 鼠标操作的平台的主页上，当前订阅上一次更新失败的那一行。
///
/// 这是后台的事，不影响现在的连接：写成一行次要色的小字，写明是订阅，旁边能直接重试。
/// 警报红在主页上留给连接失败、流量用完和到期。
class _SubSyncFailed extends StatelessWidget {
  const _SubSyncFailed({
    required this.profileId,
    required this.failure,
    required this.nodes,
    required this.color,
    this.busy = false,
  });

  /// 正在重试：这一行留着，「重试」暂时不能点。
  final bool busy;

  final int profileId;
  final SyncFailure? failure;
  final List<String> nodes;
  final Color color;

  /// 至少要多宽：图标、「重试」都写得下，原因留三个字。
  static double minWidthOn(BuildContext context) =>
      33 +
      textLineWidth(context, S.of(context).retry, const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)) +
      MediaQuery.textScalerOf(context).scale(36);

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final reason = failure;
    final text = reason == null || reason == SyncFailure.other
        ? l10n.homeSubSyncFailed
        : l10n.homeSubSyncFailedBecause(syncFailureLabel(l10n, reason, nodes: nodes));
    final style = TextStyle(fontSize: 12, height: 1.4, color: color);
    final wraps = syncFailureWraps(reason);
    return Row(
      mainAxisSize: MainAxisSize.min,
      // 有几行时，标志和「重试」在第一行旁边
      crossAxisAlignment: wraps ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Padding(
          padding: EdgeInsets.only(top: wraps ? 2 + firstLineIconInset(context, lineHeight: 12 * 1.4, icon: 13) : 0),
          child: ExcludeSemantics(child: Icon(CsIcons.syncProblem, size: 13, color: color)),
        ),
        const SizedBox(width: 4),
        // 失败是状态变化：读屏要播报
        Flexible(
          child: Semantics(
            liveRegion: true,
            child: Padding(
              // 和「重试」上下留的一样
              padding: const EdgeInsets.symmetric(vertical: 2),
              // 窗口窄时原因写不全：鼠标停上去看整句
              child: FullTextTip(
                message: text,
                child: Text(
                  text,
                  maxLines: wraps ? null : 1,
                  overflow: wraps ? null : TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Pressable(
          key: const ValueKey('home-sub-retry'),
          semanticLabel: l10n.retry,
          link: true,
          onTap: busy
              ? null
              : () => syncFromSubscriptionsPage(context, context.read<SubscriptionItemCubit>(), profileId, l10n),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Text(
              l10n.retry,
              style: style.copyWith(fontWeight: FontWeight.w700, color: busy ? color : tone.sel),
            ),
          ),
        ),
      ],
    );
  }
}

/// 页头里的小图标按钮：看得见的圆是 26，可点的范围是 48。
class _MiniButton extends StatelessWidget {
  const _MiniButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.spinning = false,
  });

  final bool spinning;

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  /// 占多宽。鼠标操作的平台上圆靠右，左边和出口 IP 隔开 8：系统字号调大、圆跟着长大时也留着。
  static double widthOn(BuildContext context) => isDesktopPlatform
      ? math.max(pointerExtent(48), CapsuleSize.readout.heightOn(context, grow: true) + 8)
      : pointerExtent(48);

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    // 和旁边的出口 IP 一样高
    final size = CapsuleSize.readout.heightOn(context, grow: isDesktopPlatform);
    final width = widthOn(context);
    return Tooltip(
      message: tooltip,
      // 读屏名称已经在按钮上：提示文字不再单独挂一个同名节点
      excludeFromSemantics: true,
      child: Pressable(
        scale: 0.92,
        onTap: onTap,
        semanticLabel: tooltip,
        child: SizedBox(
          width: width,
          height: math.max(pointerExtent(48), size),
          child: Align(
            // 鼠标操作的平台：圆的右边就是这一排的右边
            alignment: isDesktopPlatform ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              key: const ValueKey('exit-ip-refresh-body'),
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                // 鼠标操作的平台：内容面在深色下就是面板色，用面板色的圆看不见；用控件的底色
                color: isDesktopPlatform ? DesktopLook.fill(tone) : tone.card,
              ),
              child: SpinWhile(
                active: spinning,
                child: Icon(icon, size: 15, color: tone.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 网速读数：上传一行、下载一行，靠右。排成一行时，出口 IP 显示着的话只剩 85 个逻辑像素，
/// 两个数要缩到一半大小才放得下（真机上看不清）；分两行就能用原字号。
@visibleForTesting
Widget speedLines(TextStyle style, TextStyle strong, String up, String down, {bool inline = false}) {
  Widget line(String arrow, String value) => Text.rich(
    TextSpan(
      style: style,
      children: [
        TextSpan(text: '$arrow '),
        TextSpan(text: value, style: strong),
      ],
    ),
    maxLines: 1,
  );
  if (inline) {
    return Row(mainAxisSize: MainAxisSize.min, children: [line('↑', up), const SizedBox(width: 16), line('↓', down)]);
  }
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [line('↑', up), line('↓', down)],
  );
}

/// 网速最宽的写法（最多三位整数，见 [pairSpeeds]；M 比 K 宽），用来定缩放。
const String _widestSpeed = '999.9 MB/s';

/// 页头右边的实时网速。内核状态更新很频繁，所以单独成一个组件，只有这两行跟着重建。
class _SpeedText extends StatelessWidget {
  const _SpeedText({required this.style, required this.strong, this.inline = false});

  final TextStyle style;
  final TextStyle strong;

  /// 上行、下行排在一行里。
  final bool inline;

  @override
  Widget build(BuildContext context) {
    return BlocSelector<VpnBloc, VpnState, ({String up, String down})?>(
      selector: (state) {
        final status = state.clientStatus;
        // 鼠标操作的平台：新连接等它自己的第一条流量状态（见 LiveTraffic）
        if (status == null || !status.trafficAvailable || (isDesktopPlatform && !LiveTraffic.fresh.value)) return null;
        // 两个数用同一个单位（和侧栏那一行一样），一眼比得出大小
        final (down, up, unit) = pairSpeeds(down: status.downlink, up: status.uplink);
        return (up: '$up $unit', down: '$down $unit');
      },
      builder: (context, speed) {
        if (speed == null) return const SizedBox.shrink();
        // 读屏不读箭头和「/s」。不设 liveRegion：网速每秒都在变
        return Semantics(
          label: S.of(context).a11ySpeed(speed.up, speed.down),
          child: ExcludeSemantics(child: speedLines(style, strong, '${speed.up}/s', '${speed.down}/s', inline: inline)),
        );
      },
    );
  }
}

/// 连接失败时内核给的原文：最多 2 行，悬停看全文，旁边一个「复制」把全文放进剪贴板。
class _RawReason extends StatelessWidget {
  const _RawReason({required this.text, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: FullTextTip(
            message: text,
            child: Text(text, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: style),
          ),
        ),
        const SizedBox(width: 6),
        SelectionContainer.disabled(
          child: TextButton(
            onPressed: () => copyText(context, text),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              minimumSize: const Size(0, 28),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: tone.ink,
              // 按钮的字样式不接外面的默认样式：从外面接过来，字体才和旁边的原文一样，只加粗
              textStyle: DefaultTextStyle.of(context).style.merge(style).copyWith(fontWeight: FontWeight.w700),
            ),
            // 读屏用 Tab 跳到这里时不一定刚读过原文：名称里说清复制的是什么
            child: Text(S.of(context).copy, semanticsLabel: S.of(context).a11yCopyRawReason),
          ),
        ),
      ],
    );
  }
}
