import 'dart:async';
import 'dart:math' as math;

import 'package:clash_sing_app/src/ui/widgets/mobile/new_day.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/wash_background.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:clash_sing_app/src/ui/home/tv/tv_intro.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_list_edge.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 主屏现在露在外面、有电源键（连接失败的原因写在电源键下面，看得见）。
///
/// `VpnErrorListener` 靠它决定电视上连接失败时弹不弹提示条：看得见就不弹（同一件事说两遍）；
/// 在子页、被顶层页面盖住、没有订阅时照弹，不能什么都不说。
final ValueNotifier<bool> tvHomeShowsFailure = ValueNotifier<bool>(false);

/// TV 主屏：左上角是标志和应用名；左边是电源键和连接状态，右边是两组拼块——当前节点和当前订阅一组，
/// 设置一组。
///
/// TV 没有导航栏，日常要做的事都从这里出发：按确认键连接或断开；往右一格是节点，
/// 再往下是订阅和设置，按确认键打开对应的页面，按返回键回到这里（焦点回到打开它的那一行）。
/// 默认焦点在电源键上；还没有订阅时左边不放电源键，换成大号的灰色标志和「还没有订阅」，
/// 焦点落在「添加订阅」上，按下去直接打开「用手机添加订阅」页。
///
/// 与手机版一致：启动前先请求通知权限（best-effort，被拒不阻断启动）。
/// VPN 授权对话框由系统在 startVpn 时弹出，D-pad 确认。
///
/// 颜色和手机一样：电源键用电源键的那组颜色，已连接时整套配色换成品牌蓝（由根部渐变）；
/// 状态词前的圆点失败时变红。
class HomePageTv extends StatefulWidget {
  const HomePageTv({super.key});

  @override
  State<HomePageTv> createState() => _HomePageTvState();
}

class _HomePageTvState extends State<HomePageTv> with SingleTickerProviderStateMixin {
  /// 右边第一行的焦点：电源键按右键直接到这里
  final FocusNode _firstEntry = FocusNode(debugLabel: 'tv-home-first-entry');

  /// 电源键的焦点
  final FocusNode _power = FocusNode(debugLabel: 'tv-home-power');

  /// 上一次重建时有没有订阅（null：还没建过）
  bool? _hadProfile;

  /// 刚加了第一个订阅：主屏重新露出来时把焦点交给电源键
  bool _focusPowerWhenShown = false;

  /// 冷启动的开场（见 [TvIntro]）：启动画面上猫的大小。null 表示不放，或者已经放完
  double? _introFrom = TvIntro.take();
  AnimationController? _intro;
  CurvedAnimation? _introCurve;

  /// 开场开始前的等待（见 [TvIntro.delay]）
  Timer? _introWait;

  /// 开场里的猫要落到的地方：品牌位置的标志（在 [_stackKey] 那一层里的位置）
  Rect? _introTarget;
  final GlobalKey _brandLogoKey = GlobalKey();
  final GlobalKey _stackKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    connectPreparing.addListener(_onPreparing);
  }

  /// 连接请求被接受或者收掉了：状态词和电源键跟着重画。
  void _onPreparing() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    connectPreparing.removeListener(_onPreparing);
    tvHomeShowsFailure.value = false;
    _introWait?.cancel();
    _introCurve?.dispose();
    _intro?.dispose();
    _firstEntry.dispose();
    _power.dispose();
    super.dispose();
  }

  /// 开场：等第一帧排好、量到品牌位置，再等系统把窗口淡入完（[TvIntro.delay]）以后开始；放完拿掉那一层。焦点一开始就在电源键上，
  /// 开场期间按键照常。
  void _startIntro() {
    final controller = _intro = AnimationController(vsync: this, duration: TvIntro.duration);
    _introCurve = CurvedAnimation(parent: controller, curve: Motion.slide);
    controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) setState(() => _introFrom = null);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _introFrom == null) return;
      final logo = _brandLogoKey.currentContext?.findRenderObject();
      final stack = _stackKey.currentContext?.findRenderObject();
      if (logo is RenderBox && stack is RenderBox && logo.hasSize && stack.hasSize) {
        setState(() => _introTarget = logo.localToGlobal(Offset.zero, ancestor: stack) & logo.size);
      }
      _introWait = Timer(TvIntro.delay, () {
        if (mounted) controller.forward();
      });
    });
  }

  /// 启动画面上猫的大小换算到设计画布上：系统按 dp 画启动画面，画布整体放大过（见 `TvScale`）
  double _introSize(BuildContext context, double dp) {
    final view = View.of(context);
    final outer = view.physicalSize.width / view.devicePixelRatio;
    final inner = MediaQuery.sizeOf(context).width;
    return outer > 0 && inner > 0 ? dp * inner / outer : dp;
  }

  /// 加了第一个订阅（通常是在压在主屏上面的「用手机添加订阅」页里加的）以后，回到主屏时焦点落在
  /// 电源键上：下一步就是连接。不这样做的话，回来时焦点会还给离开前的那一行，
  /// 而那一行已经从「添加订阅」换成了节点行。
  void _maybeFocusPower(bool hasProfile) {
    if (_hadProfile == false && hasProfile) _focusPowerWhenShown = true;
    _hadProfile = hasProfile;
    // 两样都要看，读这两下也让主屏在被盖住、重新露出来时重建：
    // - 分支里的路由是不是在最上面（分支自己推入的页面盖住主屏时不是）；
    // - 有没有被壳外面的顶层页面（例如「用手机添加订阅」页）盖住：那时分支里的路由仍在最上面，
    //   但主屏已经不在屏幕上，动画开关被关掉。
    final shown = (ModalRoute.isCurrentOf(context) ?? true) && TickerMode.valuesOf(context).enabled;
    if (!_focusPowerWhenShown || !shown) return;
    _focusPowerWhenShown = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _power.context != null) _power.requestFocus();
    });
  }

  /// 电源键上按右键：到右边第一行。按几何找最近的会落到订阅行（右边一列的中心在它那里），
  /// 而从左往右读，第一眼看的是最上面那行。
  KeyEventResult _onPowerKey(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.arrowRight) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    if (!_firstEntry.canRequestFocus || _firstEntry.context == null) return KeyEventResult.ignored;
    _firstEntry.requestFocus();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    // select 精确订阅：仅 proxyState / profileId / 是否报错变化重建，clientStatus 高频
    // 更新不触发本页重建（TV 焦点对重建敏感）。
    final proxyState = context.select<VpnBloc, ProxyState>(
      (bloc) => bloc.state.proxyState,
    );
    final hasError = context.select<VpnBloc, bool>((bloc) => bloc.state.failure != null);
    final profileId = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.profileId,
    );
    // 测速结论只属于「这一次连接 + 这个订阅」：断开、重连、换订阅都清。节点页也这样传，写法要一样
    latencyVerdicts.useScope((profileId, proxyState is ProxyStarted));
    final hasProfile = profileId > 0;
    _maybeFocusPower(hasProfile);
    // 和 [_maybeFocusPower] 一样看主屏露没露在外面（读这两下，被盖住、重新露出来时会重建）
    tvHomeShowsFailure.value =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        TickerMode.valuesOf(context).enabled &&
        powerOperable(profileId: profileId, state: proxyState);
    final phase = withPreparing(connectionPhaseOf(proxyState, hasError: hasError));
    final l10n = S.of(context);
    // 系统关了动画：不放开场
    if (_introFrom != null && MediaQuery.disableAnimationsOf(context)) _introFrom = null;
    if (_introFrom != null && _intro == null) _startIntro();
    final introFrom = _introFrom;
    // 还没有订阅时没有电源键（按不动的键不放出来）：和手机的空主页一样，一个大号的灰色标志，
    // 「还没有订阅」，一句话说订阅从哪里来；要做的事（添加订阅）在右边，焦点在那里。
    // 订阅删光了、内核还没停下时仍放电源键，能按它断开（和手机同一条判断）
    final left = powerOperable(profileId: profileId, state: proxyState)
        ? TvDefaultFocus(
            enabled: hasProfile,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Focus(
                  canRequestFocus: false,
                  skipTraversal: true,
                  onKeyEvent: _onPowerKey,
                  child: _PowerButton(phase: phase, focusNode: _power),
                ),
                // 连接中停在电源键外面的那一圈不压到状态词：状态词从那一圈的外沿再往下一点开始
                const SizedBox(height: _HomeWash.halo - _PowerButton.size / 2 + 6),
                _StatusLine(phase: phase),
                const SizedBox(height: 6),
                _Hint(phase: phase, power: _power),
              ],
            ),
          )
        : const _Empty();
    // 右边两组拼块，和手机主页一样：订阅和节点拼成一组（都是「现在走的是哪条线路」），
    // 设置另成一组。没有订阅时第一组只有「添加订阅」一块。
    // 字号放大、一列放不下时：走到第一行滚到顶，走到最后一行滚到底，整行连同放大的那一点都露出来。
    final entries = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasProfile)
          TvTileColumn(tiles: [
            (r) => TvListEdge(first: true, child: _NodeEntry(focusNode: _firstEntry, radius: r)),
            (r) => _SubEntry(profileId: profileId, radius: r),
          ])
        else
          TvDefaultFocus(
            child: TvTileColumn(tiles: [
              (r) => TvListEdge(
                    first: true,
                    child: _Entry(
                      key: const ValueKey('tv-home-add-sub'),
                      focusNode: _firstEntry,
                      radius: r,
                      icon: CsIcons.add,
                      primary: true,
                      title: l10n.addSubscription,
                      subtitle: Text(l10n.tvAddByPhone),
                      onActivate: () => context.push(AppRouter.tvWebImport),
                    ),
                  ),
            ]),
          ),
        const SizedBox(height: TvStyle.gap),
        TvTileColumn(tiles: [
          (r) => TvListEdge(
                last: true,
                child: _Entry(
                  key: const ValueKey('tv-home-settings'),
                  radius: r,
                  icon: CsIcons.settings,
                  title: l10n.settings,
                  onActivate: () => context.go(AppRouter.settings),
                ),
              ),
        ]),
      ],
    );
    final home = _HomeWash(
      phase: phase,
      child: Scaffold(
        backgroundColor: const Color(0x00000000),
        body: SafeArea(
          child: Padding(
            // 右边少留放大的那一点：右边一列里面留了它（见下面），行的右边仍离屏幕边 [TvStyle.pageX]
            padding: const EdgeInsets.fromLTRB(
              TvStyle.pageX,
              TvStyle.pageTop,
              TvStyle.pageX - TvStyle.focusGrowRoomX,
              TvStyle.pageBottom,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Brand(logoKey: _brandLogoKey, hideLogo: introFrom != null),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: Center(child: SingleChildScrollView(child: left)),
                      ),
                      const SizedBox(width: TvStyle.pageX),
                      Expanded(
                        flex: 6,
                        child: Center(
                          child: SingleChildScrollView(
                            // 留出拿到焦点的行放大的那一点：滚动区域贴着行的边，不留就被切掉
                            padding: const EdgeInsets.symmetric(
                              horizontal: TvStyle.focusGrowRoomX,
                              vertical: TvStyle.focusGrowRoomY,
                            ),
                            child: entries,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // 开场那一层盖在上面；放完只拿掉这一层，下面的主屏不重建
    final page = Stack(
      key: _stackKey,
      fit: StackFit.passthrough,
      children: [
        // 开场那一层每帧都在变，主屏本身不跟着每帧重画
        RepaintBoundary(child: home),
        if (introFrom != null && _introCurve != null)
          Positioned.fill(
            child: TvIntroLayer(
              key: const ValueKey('tv-home-intro'),
              progress: _introCurve!,
              from: _introSize(context, introFrom),
              target: _introTarget,
              endColor: AppTone.of(context).sel,
            ),
          ),
      ],
    );
    // 一离开「已连接」就清测速结论。build 里也会声明范围，但 build 是按帧取样的，一帧之内断开又连上时
    // 看不到中间那一下，所以这里按每一次状态变化来（和手机主页一样）。主屏一直在树里，节点页也靠这一处
    return BlocListener<VpnBloc, VpnState>(
      listenWhen: (previous, current) =>
          previous.proxyState is ProxyStarted && current.proxyState is! ProxyStarted,
      listener: (context, state) {
        latencyVerdicts.useScope((context.read<ProfileCubit>().state.profileId, false));
        // 前后都是已连接，不会因此重建：通知写着「超时」的地方重画
        latencyVerdicts.tick.value++;
      },
      child: page,
    );
  }
}

/// 主屏的底色：和手机同一种——连上时品牌色从电源键的位置铺满整个主屏，断开或失败时沿原路收回，
/// 正在连接时电源键外面停着一小圈（不呼吸、不循环）。只有主屏这样铺；节点、订阅、设置这些子页
/// 只跟着根部的配色渐变。系统里关了动画时不铺，直接换色（和手机一样）。
///
/// 铺开的圆心是电源键的中心：每次重建后量一下电源键的位置，变了才更新。
class _HomeWash extends StatefulWidget {
  const _HomeWash({required this.phase, required this.child});

  final ConnectionPhase phase;
  final Widget child;

  /// 连接中停住的那一小圈：比电源键（连同聚焦时外面的焦点框）大一圈，露出一道浅色的环
  static const double halo = _PowerButton.size / 2 + TvStyle.focusReach + 26;

  @override
  State<_HomeWash> createState() => _HomeWashState();
}

class _HomeWashState extends State<_HomeWash> {
  /// 电源键中心离右边和下边的距离（[WashBackground.origin] 的约定）
  Offset _origin = Offset.zero;

  void _measure() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final disc = _findDisc();
    if (box is! RenderBox || !box.hasSize || disc == null || !disc.hasSize) return;
    final center = disc.localToGlobal(disc.size.center(Offset.zero), ancestor: box);
    final origin = Offset(box.size.width - center.dx, box.size.height - center.dy);
    if ((origin - _origin).distance > 0.5) setState(() => _origin = origin);
  }

  /// 在本组件下面找电源键那个圆
  RenderBox? _findDisc() {
    RenderBox? found;
    void visit(Element element) {
      if (found != null) return;
      if (element.widget.key == _PowerButton.discKey) {
        final object = element.renderObject;
        if (object is RenderBox) found = object;
        return;
      }
      element.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    return found;
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
    return WashBackground(
      phase: widget.phase,
      origin: _origin,
      halo: _HomeWash.halo,
      child: widget.child,
    );
  }
}

/// 主屏右边的一行入口：图标、标题、标题下面一行读数，按确认键去别的页面。
///
/// 末尾不放手机列表那种向右的箭头：电视上它像在说「按右键」，按右键却不动；能按由焦点的样子说明。
class _Entry extends StatelessWidget {
  const _Entry({
    super.key,
    required this.icon,
    required this.title,
    required this.onActivate,
    this.titleWidget,
    this.subtitle,
    this.trailing,
    this.primary = false,
    this.focusNode,
    this.radius,
  });

  /// 外面要把焦点直接交给这一行时传入
  final FocusNode? focusNode;

  /// 在拼块里的圆角
  final BorderRadius? radius;

  final IconData icon;
  final String title;

  /// 代替 [title] 的标题（例如节点名只写前半段）；读屏要读的和画出来的不一样时由它自己写明
  final Widget? titleWidget;
  final Widget? subtitle;

  /// 箭头前面的读数（例如延迟）
  final Widget? trailing;

  /// 主要动作（添加订阅）：图标放在深蓝圆里
  final bool primary;
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return TvCard(
      focusNode: focusNode,
      radius: radius,
      padding: const EdgeInsets.fromLTRB(18, 14, 16, 14),
      minHeight: 72,
      onActivate: onActivate,
      leading: primary
          ? DecoratedBox(
              decoration: BoxDecoration(shape: BoxShape.circle, color: tone.sel),
              child: SizedBox.square(dimension: 40, child: Icon(icon, size: 24, color: tone.onSel)),
            )
          : SizedBox(width: 40, child: Icon(icon, size: 26, color: tone.mut)),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DefaultTextStyle.merge(
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: TvStyle.title, height: 1.3, fontWeight: FontWeight.w700, color: tone.ink),
                  child: titleWidget ?? Text(title),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  DefaultTextStyle.merge(
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: TvStyle.label, color: tone.mut),
                    child: subtitle!,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ],
      ),
    );
  }
}

/// 节点行：连接后写当前实际用的节点（默认组一路选下去的最后一个）、它所在的组和延迟；
/// 没连接时写「连接后才能换节点」，刚连上、分组还没到时写「请稍候」，直连时写「直连，不经过节点」。
/// 按确认键打开节点页。
class _NodeEntry extends StatelessWidget {
  const _NodeEntry({this.focusNode, this.radius});

  final FocusNode? focusNode;
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    final group = context.select<GroupCubit, ClientGroup?>((cubit) => cubit.state.groups.lastOrNull);
    final item = group?.items?.firstWhereOrNull((item) => item.tag == group.selected);
    void open() => context.go(AppRouter.proxies);
    final connected = context.select<VpnBloc, bool>((bloc) => bloc.state.proxyState is ProxyStarted);
    // 直连时流量不经过节点，不写节点名和延迟
    final direct =
        connected && isDirectMode(context.select<VpnBloc, String?>((bloc) => bloc.state.clashMode?.currentMode));
    if (direct || group == null || item == null) {
      // 已经连上、分组还没到（刚连上的那一下）：写「请稍候」，不写「连接后才能换节点」
      return _Entry(
        key: const ValueKey('tv-home-node'),
        focusNode: focusNode,
        radius: radius,
        icon: CsIcons.public,
        title: l10n.outbounds,
        subtitle: Text(
          direct
              ? l10n.directNoProxy
              : connected
              ? l10n.pleaseWait
              : l10n.tvConnectToSwitchNode,
        ),
        onActivate: open,
      );
    }
    return _Entry(
      key: const ValueKey('tv-home-node'),
      focusNode: focusNode,
      radius: radius,
      icon: CsIcons.public,
      title: item.tag,
      // 画面上只写「|」前面的一段，读屏读完整的名字
      titleWidget: Text(
        splitNodeName(item.tag).primary,
        semanticsLabel: spokenNodeName(item.tag, l10n.a11ySeparator),
      ),
      subtitle: Text(group.tag),
      // 测不通、结论到期时只重画延迟这一格，主屏不重建
      trailing: ListenableBuilder(
        listenable: latencyVerdicts.tick,
        builder: (context, _) {
          final timedOut = latencyVerdicts.timedOut(group.tag, urlTestTime: item.urlTestTime, node: item.tag);
          return LatencyText(
            delay: timedOut ? 0 : item.urlTestDelay,
            tested: timedOut || item.urlTestTime != 0,
            size: TvStyle.title,
            unitSize: 12,
            timeoutSize: TvStyle.label,
            // 一屏很多个延迟数字：测速时改颜色变淡，不给每个数字套一层透明度
            dimWithColor: true,
          );
        },
      ),
      onActivate: open,
    );
  }
}

/// 订阅行：当前订阅的名字，下面是剩余流量和到期两格读数（和手机订阅卡片里的同一种读数）。
/// 按确认键打开订阅页。
///
/// 数据来自 SubscriptionItemCubit 缓存；未加载/加载中/错误一律渲染占位 '--'，
/// 不得让错误冒泡（TV 主屏始终可用）。
class _SubEntry extends StatelessWidget {
  const _SubEntry({required this.profileId, this.radius});

  final int profileId;
  final BorderRadius? radius;

  @override
  Widget build(BuildContext context) => NewDayBuilder(builder: _build);

  Widget _build(BuildContext context, DateTime now) {
    final l10n = S.of(context);
    final entry = context.select<SubscriptionItemCubit, SubscriptionItemEntry?>(
      (cubit) => cubit.state.items[profileId],
    );
    void open() => context.go(AppRouter.subs);
    final profile = entry?.profile;
    if (entry == null || entry.isLoading || profile == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) {
          context.read<SubscriptionItemCubit>().ensureLoaded(profileId);
        }
      });
      return _Entry(
        key: const ValueKey('tv-home-sub'),
        radius: radius,
        icon: CsIcons.bookmark,
        title: l10n.subscriptions,
        subtitle: const Text('--'),
        onActivate: open,
      );
    }
    return _Entry(
      key: const ValueKey('tv-home-sub'),
      radius: radius,
      icon: CsIcons.bookmark,
      title: profile.name,
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: SubscriptionReadout(
          small: true,
          scale: TvStyle.readoutScale,
          summary: summarizeSubscription(
            usedBytes: entry.usedData,
            totalBytes: entry.totalData,
            expireAt: expiryDate(profile.expireAt),
            now: now,
          ),
        ),
      ),
      onActivate: open,
    );
  }
}

/// 左上角的标志和应用名：和手机主页页头的同一种（标志用选中深蓝，名字是正文色粗体），
/// 按电视的字阶放大。只能看，不拿焦点。只有主屏有这一行，子页的标题已经说明了是哪一页。
///
/// 颜色每次重建时从当时的色调取：连上以后整套配色换成品牌蓝，标志跟着换成那一组的选中色，
/// 在铺开的底色上照样看得清。
class _Brand extends StatelessWidget {
  const _Brand({required this.logoKey, required this.hideLogo});

  final Key logoKey;

  /// 冷启动的开场期间不画标志：开场里的那只猫正落到这里
  final bool hideLogo;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      child: Row(
        key: const ValueKey('tv-home-brand'),
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            'assets/images/logo.svg',
            key: logoKey,
            width: TvStyle.brandLogo,
            height: TvStyle.brandLogo,
            // 开场期间画成透明（不套一层透明度：那一层在开场以后也要一直单独合成）
            colorFilter: ColorFilter.mode(hideLogo ? const Color(0x00000000) : tone.sel, BlendMode.srcIn),
            // 装饰：读屏读后面的应用名
            excludeFromSemantics: true,
          ),
          const SizedBox(width: 12),
          Text(
            S.of(context).appTitle,
            maxLines: 1,
            style: TextStyle(fontSize: TvStyle.brandName, height: 1.2, fontWeight: FontWeight.w700, color: tone.ink),
          ),
        ],
      ),
    );
  }
}

/// 还没有订阅时主屏的左边：大号的灰色标志、「还没有订阅」、一句话说订阅从哪里来
/// （和手机的空主页同一个版式）。只能看，不拿焦点。
class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          'assets/images/logo.svg',
          key: const ValueKey('tv-home-empty-logo'),
          width: TvStyle.emptyLogo,
          height: TvStyle.emptyLogo,
          colorFilter: ColorFilter.mode(tone.mut, BlendMode.srcIn),
          excludeFromSemantics: true,
        ),
        const SizedBox(height: 28),
        Text(
          l10n.noSubscriptionsYet,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: TvStyle.pageTitle, height: 1.25, fontWeight: FontWeight.w700, color: tone.ink),
        ),
        const SizedBox(height: 10),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Text(
            // 两句话各占一行：在一句的中间折行不好读
            l10n.firstRunHint.replaceAll(RegExp(r'(?<=[。.])\s*(?=\S)'), '\n'),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: TvStyle.body, height: 1.5, color: tone.mut),
          ),
        ),
      ],
    );
  }
}

/// 状态：圆点加一个大字的词。连接失败时圆点是红的。
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.phase});

  final ConnectionPhase phase;

  @override
  Widget build(BuildContext context) {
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
    final failed = phase == ConnectionPhase.failed;
    return Semantics(
      liveRegion: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(shape: BoxShape.circle, color: failed ? tone.bad : tone.dot),
            child: const SizedBox.square(dimension: 14),
          ),
          const SizedBox(width: 12),
          // 字号放大、词又长（英文）时整个词缩小到放得下，不截断、不撑破这一栏
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: CjkLift(
                text: word,
                fontSize: TvStyle.status,
                child: Text(
                  word,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: TvStyle.status,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: failed ? tone.bad : tone.ink,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 状态下面一行小字：按确认键做什么。电视上没有「点击」。只在焦点在电源键上时写
/// （焦点在别处时按确认键打开的是别的）；正在启停时、焦点不在电源键上时这一行留空，不跳。
///
/// 连接失败时写上一次为什么没连上、该怎么办（和手机电源键旁边那一句同样的原因），
/// 报警红，一直留到下一次开始连接为止：失败时弹出的提示条几秒后就消失了，
/// 回到主屏的人还要看得到原因。
class _Hint extends StatelessWidget {
  const _Hint({required this.phase, required this.power});

  final ConnectionPhase phase;

  /// 电源键的焦点：「按确认键…」只在焦点在电源键上时写，别的时候按确认键打开的是别的
  final FocusNode power;

  @override
  Widget build(BuildContext context) {
    final failure = context.select<VpnBloc, VpnErrorKind?>((bloc) => bloc.state.failure);
    return ListenableBuilder(
      listenable: power,
      builder: (context, _) => _line(context, failure, onPower: power.hasFocus),
    );
  }

  /// [onPower]：焦点在不在电源键上
  String _text(S l10n, VpnErrorKind? failure, {required bool onPower}) {
    if (phase == ConnectionPhase.failed) {
      // 失败原因一直留着；焦点不在电源键上时只写原因（原因不明时状态词已经写了「连接失败」）
      final reason = switch (failure) {
        VpnErrorKind.permissionDenied => l10n.connectFailNoPermission,
        VpnErrorKind.ruleSetDownload => l10n.connectFailRuleSet,
        _ => null,
      };
      final retry = failure == VpnErrorKind.permissionDenied ? l10n.tvPressToRetryAllowVpn : l10n.tvPressToRetry;
      if (!onPower) return reason ?? '';
      return reason == null ? retry : l10n.connectFailThen(reason, retry);
    }
    if (!onPower) return '';
    return switch (phase) {
      ConnectionPhase.connected => l10n.tvPressToDisconnect,
      ConnectionPhase.connecting || ConnectionPhase.disconnecting => '',
      _ => l10n.tvPressToConnect,
    };
  }

  Widget _line(BuildContext context, VpnErrorKind? failure, {required bool onPower}) {
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    final failed = phase == ConnectionPhase.failed;
    final style = TextStyle(
      fontSize: TvStyle.body,
      height: 1.5,
      fontWeight: failed ? FontWeight.w600 : FontWeight.w400,
      color: failed ? tone.bad : tone.mut,
    );
    final text = _text(l10n, failure, onPower: onPower);
    return LayoutBuilder(
      builder: (context, constraints) {
        // 高度按焦点在电源键上时的那段字留（它最长，可能两行）：焦点移走、字变短时，
        // 电源键和状态词不跟着上下跳。至少一行高：正在启停时这一行是空的
        // 量的时候和 Text 画的时候用同一套：继承的字体和字距、语言、行高规则，否则折行的地方不一样
        final width = math.min(400.0, constraints.maxWidth);
        final inherited = DefaultTextStyle.of(context);
        final full = TextPainter(
          text: TextSpan(text: _text(l10n, failure, onPower: true), style: inherited.style.merge(style)),
          textAlign: TextAlign.center,
          textDirection: Directionality.of(context),
          locale: Localizations.maybeLocaleOf(context),
          textScaler: MediaQuery.textScalerOf(context),
          textHeightBehavior: inherited.textHeightBehavior ?? DefaultTextHeightBehavior.maybeOf(context),
          textWidthBasis: inherited.textWidthBasis,
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: width);
        final minHeight = math.max(TvStyle.body * 1.5, full.height);
        full.dispose();
        return ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight, maxWidth: width),
          child: Text(text, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: style),
        );
      },
    );
  }
}

/// 大开关：直径 [_PowerButton.size] 的圆形按钮。
///
/// stopped → `startVpn()`、started → `stopVpn()`、starting → 取消这一次连接。正在断开时
/// 按确认键不做任何事，但焦点留在电源键上——变成不能聚焦的话，焦点会掉出页面，
/// 连接好之后遥控器要先按方向键才找得回来。还没有订阅时主屏不放电源键（见 [_Empty]）。
///
/// 颜色和手机的电源键一样：未连接是空心圆，已连接是品牌蓝实心。正在启停时不转圈（见下面）。
/// 聚焦时外面一圈焦点框并放大一点（见 [TvStyle]）。
class _PowerButton extends StatefulWidget {
  const _PowerButton({required this.phase, required this.focusNode});

  final ConnectionPhase phase;
  final FocusNode focusNode;

  static const double size = 152;

  /// 电源键那个圆：测试按它找电源键；主屏底色按它的中心铺开
  static const discKey = ValueKey('tv-power-button');

  @override
  State<_PowerButton> createState() => _PowerButtonState();
}

class _PowerButtonState extends State<_PowerButton> {
  FocusNode get _node => widget.focusNode;

  /// 正在断开：按确认键不响应（焦点仍留在这里）
  bool get _busy => widget.phase == ConnectionPhase.disconnecting;

  Future<void> _activate() async {
    switch (widget.phase) {
      case ConnectionPhase.idle || ConnectionPhase.failed:
        // 和手机同一套连接前的检查；检查还在走的时候再按不重走
        await requestConnect(context);
      case ConnectionPhase.connected:
        requestDisconnect(context);
      case ConnectionPhase.connecting:
        requestCancelConnect(context);
      case ConnectionPhase.disconnecting:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final direct = isDirectMode(context.select<VpnBloc, String?>((b) => b.state.clashMode?.currentMode));
    final tone = AppTone.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final focused = _node.hasFocus;
    final busy = _busy;
    const size = _PowerButton.size;
    final l10n = S.of(context);
    final button = FocusableActionDetector(
      focusNode: _node,
      // 焦点变化需手动重建子树，刷新放大和外面的焦点框
      onFocusChange: (_) => setState(() {}),
      // 遥控器 OK 键在 Android 上映射为 Enter/Select；键盘测试用空格
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => _activate(),
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        // 点击时顺带聚焦，与遥控器路径共享同一套聚焦视觉
        onTap: !busy
            ? () {
                _node.requestFocus();
                _activate();
              }
            : null,
        child: AnimatedScale(
          scale: focused ? 1 + 2 * TvStyle.focusLift / size : 1.0,
          duration: still ? Duration.zero : Motion.press,
          curve: Motion.slide,
          // 正在启停时不在外面转圈：一直转的圈在弱的电视盒子上每帧都要重画，
          // 而且一转就是好几秒。正在连接由主屏底色停在电源键外面的那一圈和状态词说明。
          // 颜色直接取当时主题里的：连接 / 断开时整套配色由根部渐变。
          // 不带模糊的光晕：连接的那一下由主屏底色从电源键铺开来表现（见 [_HomeWash]），
          // 模糊阴影在配色渐变的每一帧都要重画，弱的电视盒子上这是最费的一块。
          child: CustomPaint(
            foregroundPainter: focused ? _FocusRing(tone.ink) : null,
            child: DecoratedBox(
              key: _PowerButton.discKey,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: tone.power,
                border: Border.all(color: tone.powerRing, width: 3),
              ),
              child: SizedBox.square(
                dimension: size,
                child: Icon(CsIcons.power, size: 64, color: tone.onPower),
              ),
            ),
          ),
        ),
      ),
    );
    // 读屏：和手机的电源键一样，是一颗开关，名称是现在的状态
    return Semantics(
      container: true,
      button: true,
      enabled: !busy,
      toggled: widget.phase == ConnectionPhase.connected || widget.phase == ConnectionPhase.connecting,
      label: switch (widget.phase) {
        ConnectionPhase.idle => l10n.notConnected,
        ConnectionPhase.connecting => l10n.actionCancelConnect,
        ConnectionPhase.connected => direct ? l10n.connectedDirect : l10n.connected,
        ConnectionPhase.disconnecting => l10n.a11yDisconnecting,
        ConnectionPhase.failed => l10n.connectFailed,
      },
      child: button,
    );
  }
}

class _FocusRing extends CustomPainter {
  _FocusRing(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => paintTvFocusRing(canvas, size, color);

  @override
  bool shouldRepaint(_FocusRing old) => old.color != color;
}
