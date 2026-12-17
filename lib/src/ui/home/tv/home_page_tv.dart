import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/home/subscription_fresh_gate.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/wash_background.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/subscription_summary.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/local_network_permission.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/notification_permission.dart';
import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// TV 主屏：左边是电源键和连接状态，右边是几行入口——当前节点、当前订阅、设置。
///
/// TV 没有导航栏，日常要做的事都从这里出发：按确认键连接或断开；往右一格是节点，
/// 再往下是订阅和设置，按确认键打开对应的页面，按返回键回到这里（焦点回到打开它的那一行）。
/// 默认焦点在电源键上；还没有订阅时电源键不能用，焦点落在「添加订阅」上，按下去直接打开
/// Web 导入。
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

class _HomePageTvState extends State<HomePageTv> {
  /// 右边第一行的焦点：电源键按右键直接到这里
  final FocusNode _firstEntry = FocusNode(debugLabel: 'tv-home-first-entry');

  @override
  void dispose() {
    _firstEntry.dispose();
    super.dispose();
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
    final hasProfile = profileId > 0;
    final phase = connectionPhaseOf(proxyState, hasError: hasError);
    final l10n = S.of(context);
    final power = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onPowerKey,
          child: _PowerButton(state: proxyState, usable: hasProfile),
        ),
        const SizedBox(height: 28),
        _StatusLine(phase: phase),
        const SizedBox(height: 6),
        _Hint(phase: phase, hasProfile: hasProfile),
      ],
    );
    final entries = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasProfile) ...[
          _NodeEntry(focusNode: _firstEntry),
          _SubEntry(profileId: profileId),
        ] else
          TvDefaultFocus(
            child: _Entry(
              key: const ValueKey('tv-home-add-sub'),
              focusNode: _firstEntry,
              icon: CsIcons.add,
              primary: true,
              title: l10n.addSubscription,
              subtitle: Text(l10n.webImport),
              onActivate: () => context.push(AppRouter.tvWebImport),
            ),
          ),
        _Entry(
          key: const ValueKey('tv-home-settings'),
          icon: CsIcons.settings,
          title: l10n.settings,
          onActivate: () => context.go(AppRouter.settings),
        ),
      ],
    );
    return _HomeWash(
      phase: phase,
      child: Scaffold(
        backgroundColor: const Color(0x00000000),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(TvStyle.pageX, TvStyle.pageTop, TvStyle.pageX, TvStyle.pageBottom),
            child: Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Center(
                    child: SingleChildScrollView(
                      child: hasProfile ? TvDefaultFocus(child: power) : power,
                    ),
                  ),
                ),
                const SizedBox(width: TvStyle.pageX),
                Expanded(
                  flex: 6,
                  child: Center(child: SingleChildScrollView(child: entries)),
                ),
              ],
            ),
          ),
        ),
      ),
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

  /// 连接中停住的那一小圈：比电源键（连同焦点框和外圈的转圈）大一圈，露出一道浅色的环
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

/// 主屏右边的一行入口：图标、标题、标题下面一行读数，末尾一个向右的箭头（按下去去别的页面）。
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
  });

  /// 外面要把焦点直接交给这一行时传入
  final FocusNode? focusNode;

  final IconData icon;
  final String title;

  /// 代替 [title] 的标题（例如节点名要去掉旗）；无障碍读的仍是 [title]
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
          const SizedBox(width: 8),
          Icon(CsIcons.chevronRight, size: 26, color: tone.mut),
        ],
      ),
    );
  }
}

/// 节点行：连接后写当前实际用的节点（默认组一路选下去的最后一个）、它所在的组和延迟；
/// 没连接时只写「连接后才能看到节点」。按确认键打开节点页。
class _NodeEntry extends StatelessWidget {
  const _NodeEntry({this.focusNode});

  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    final group = context.select<GroupCubit, ClientGroup?>((cubit) => cubit.state.groups.lastOrNull);
    final item = group?.items?.firstWhereOrNull((item) => item.tag == group.selected);
    void open() => context.go(AppRouter.proxies);
    if (group == null || item == null) {
      return _Entry(
        key: const ValueKey('tv-home-node'),
        focusNode: focusNode,
        icon: CsIcons.public,
        title: l10n.outbounds,
        subtitle: Text(l10n.connectToSeeProxies),
        onActivate: open,
      );
    }
    final timedOut = latencyVerdicts.timedOut(group.tag, urlTestTime: item.urlTestTime, node: item.tag);
    return _Entry(
      key: const ValueKey('tv-home-node'),
      focusNode: focusNode,
      icon: CsIcons.public,
      title: item.tag,
      titleWidget: Text(splitNodeName(item.tag).primary),
      subtitle: Text(group.tag),
      trailing: LatencyText(
        delay: timedOut ? 0 : item.urlTestDelay,
        tested: timedOut || item.urlTestTime != 0,
        size: TvStyle.title,
        unitSize: 12,
        timeoutSize: TvStyle.label,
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
  const _SubEntry({required this.profileId});

  final int profileId;

  @override
  Widget build(BuildContext context) {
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
        icon: CsIcons.bookmark,
        title: l10n.subscriptions,
        subtitle: const Text('--'),
        onActivate: open,
      );
    }
    return _Entry(
      key: const ValueKey('tv-home-sub'),
      icon: CsIcons.bookmark,
      title: profile.name,
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 2),
        child: SubscriptionReadout(
          small: true,
          summary: summarizeSubscription(
            usedBytes: entry.usedData,
            totalBytes: entry.totalData,
            expireAt: expiryDate(profile.expireAt),
          ),
        ),
      ),
      onActivate: open,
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
    final word = switch (phase) {
      ConnectionPhase.idle => l10n.notConnected,
      ConnectionPhase.connecting => l10n.connecting,
      ConnectionPhase.connected => l10n.connected,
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
          CjkLift(
            text: word,
            fontSize: TvStyle.status,
            child: Text(
              word,
              style: TextStyle(
                fontSize: TvStyle.status,
                height: 1.25,
                fontWeight: FontWeight.w700,
                color: failed ? tone.bad : tone.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 状态下面一行小字：按确认键做什么。电视上没有「点击」。正在启停时这一行留空、不跳。
/// 还没有订阅时写「还没有订阅」：这时电源键按不动。
class _Hint extends StatelessWidget {
  const _Hint({required this.phase, required this.hasProfile});

  final ConnectionPhase phase;
  final bool hasProfile;

  @override
  Widget build(BuildContext context) {
    final l10n = S.of(context);
    final text = !hasProfile
        ? l10n.noSubscriptionsYet
        : switch (phase) {
            ConnectionPhase.idle || ConnectionPhase.failed => l10n.tvPressToConnect,
            ConnectionPhase.connected => l10n.tvPressToDisconnect,
            ConnectionPhase.connecting || ConnectionPhase.disconnecting => '',
          };
    return SizedBox(
      height: TvStyle.body * 1.5,
      child: Text(
        text,
        style: TextStyle(fontSize: TvStyle.body, color: AppTone.of(context).mut),
      ),
    );
  }
}

/// 大开关：直径 [_PowerButton.size] 的圆形按钮。
///
/// stopped → `startVpn()`、started → `stopVpn()`。正在启停（starting/stopping）时
/// 按确认键不做任何事，但焦点留在电源键上——变成不能聚焦的话，焦点会掉出页面，
/// 连接好之后遥控器要先按方向键才找得回来。还没有订阅时（[usable] 为 false）变淡、不能聚焦。
///
/// 颜色和手机的电源键一样：未连接是空心圆，已连接是品牌蓝实心带光晕，正在启停时外圈转。
/// 聚焦时外面一圈焦点框并放大一点（见 [TvStyle]）。
class _PowerButton extends StatefulWidget {
  const _PowerButton({required this.state, required this.usable});

  final ProxyState state;
  final bool usable;

  static const double size = 152;

  /// 电源键那个圆：测试按它找电源键；主屏底色按它的中心铺开
  static const discKey = ValueKey('tv-power-button');

  @override
  State<_PowerButton> createState() => _PowerButtonState();
}

class _PowerButtonState extends State<_PowerButton> {
  final FocusNode _node = FocusNode();

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  /// 正在启动/停止：按确认键不响应（焦点仍留在这里）
  bool get _busy => switch (widget.state) {
    ProxyStopped() || ProxyStarted() => false,
    ProxyStarting() || ProxyStopping() => true,
  };

  Future<void> _activate() async {
    switch (widget.state) {
      case ProxyStopped():
        // 与手机端一致：先请求通知权限；返回值不接，权限被拒也照常启动
        await notificationPermissionChecker(context);
        if (!mounted) return;
        // 与手机端一致：Android 17 起本地网络权限也在连接前申请（best-effort）
        await localNetworkPermissionChecker(context);
        if (!mounted) return;
        // 与手机端一致：连接前检查订阅是否过期，超时/失败都放行
        await ensureSubscriptionFresh();
        if (!mounted) return;
        context.read<VpnBloc>().add(const VpnStartRequested());
      case ProxyStarted():
        context.read<VpnBloc>().add(const VpnStopRequested());
      case ProxyStarting() || ProxyStopping():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final focused = _node.hasFocus;
    final busy = _busy;
    const size = _PowerButton.size;
    final button = FocusableActionDetector(
      focusNode: _node,
      enabled: widget.usable,
      // 焦点变化需手动重建子树，驱动放大/外框视觉刷新（同 TvCard）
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
        onTap: widget.usable && !busy
            ? () {
                _node.requestFocus();
                _activate();
              }
            : null,
        child: AnimatedScale(
          scale: focused ? 1 + 2 * TvStyle.focusLift / size : 1.0,
          duration: still ? Duration.zero : Motion.press,
          curve: Motion.slide,
          child: SizedBox.square(
            dimension: size,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                if (busy)
                  Positioned.fill(
                    left: -TvStyle.focusReach,
                    top: -TvStyle.focusReach,
                    right: -TvStyle.focusReach,
                    bottom: -TvStyle.focusReach,
                    child: CircularProgressIndicator(
                      strokeWidth: TvStyle.focusRingWidth,
                      color: tone.sel,
                      backgroundColor: const Color(0x00000000),
                    ),
                  ),
                // 颜色直接取当时主题里的：连接 / 断开时整套配色由根部渐变。
                // 不带模糊的光晕：连接的那一下由主屏底色从电源键铺开来表现（见 [_HomeWash]），
                // 模糊阴影在配色渐变的每一帧都要重画，弱的电视盒子上这是最费的一块
                CustomPaint(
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
              ],
            ),
          ),
        ),
      ),
    );
    // 还没有订阅：电源键按不动，画淡一些
    return widget.usable ? button : Opacity(opacity: 0.45, child: button);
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
