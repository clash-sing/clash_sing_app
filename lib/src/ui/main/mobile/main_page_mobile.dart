import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart' show proxiesSearchRequest, proxiesTestRequest;
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/floating_bar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/phase_announcer.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_button.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_hint.dart';
import 'package:clash_sing_app/src/ui/main/mobile/wash_background.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 手机端的主框架：各个页面共用一条悬浮的底部栏（四项导航加电源键）。
///
/// 页面内容铺满整屏，从底部栏后面滚过去并在那里淡出；页面底色由这里统一画
/// （连上时品牌蓝从电源键铺开），所以这些页面自己的底色是透明的。
class MainPageMobile extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  const MainPageMobile({required this.navigationShell, super.key});

  /// 底部栏离屏幕边的距离。
  static const double _margin = 12;

  /// 底部栏最宽这么多；更宽的屏上栏居中。
  static const double _barMaxWidth = 560;

  @override
  Widget build(BuildContext context) => isDesktopPlatform
      // 桌面上连接请求被接受、前置检查还在走的那一段也算连接中（见 withPreparing）：它变了跟着重画
      ? ValueListenableBuilder<bool>(valueListenable: connectPreparing, builder: (context, _, _) => _build(context))
      : _build(context);

  Widget _build(BuildContext context) {
    final proxyState = context.select<VpnBloc, ProxyState>((b) => b.state.proxyState);
    // 失败留到下一次开始连接或连上为止（见 VpnState.failure）
    final failure = context.select<VpnBloc, VpnErrorKind?>((b) => b.state.failure);
    final hasError = failure != null;
    // 「没有订阅」只在内核停着时才算数：连着（或正在启停）的时候订阅没了，
    // 电源键照实际状态显示，仍然能断开
    final hasSubscription = powerOperable(
      profileId: context.select<ProfileCubit, int>((c) => c.state.profileId),
      state: proxyState,
    );
    final phase = hasSubscription
        ? withPreparing(connectionPhaseOf(proxyState, hasError: hasError))
        : ConnectionPhase.idle;
    final inset = MediaQuery.paddingOf(context).bottom;
    final dark = Theme.of(context).brightness == Brightness.dark;
    // 电源键中心离右边、下边的距离：栏的边距 + 栏的内边距 + 半个电源键。
    // 栏在右边让出安全区；可用宽度超过 560 时栏居中，右边还多出一截
    final pad = MediaQuery.paddingOf(context);
    final barRoom = MediaQuery.sizeOf(context).width - _margin * 2 - pad.left - pad.right;
    final barInset = barRoom > _barMaxWidth ? (barRoom - _barMaxWidth) / 2 : 0.0;
    final contentRoom = MediaQuery.sizeOf(context).width;
    final origin = Offset(
      _margin + pad.right + barInset + 6 + PowerButton.size / 2,
      _margin + 6 + PowerButton.size / 2 + inset,
    );

    void power() {
      if (!hasSubscription) {
        // 没有订阅：这颗键的读屏名称是「添加订阅」，点了就去添加
        context.push(AppRouter.editSub);
      } else if (phase == ConnectionPhase.connected) {
        requestDisconnect(context);
      } else {
        requestConnect(context);
      }
    }

    // 桌面上把窗口拖窄以后走的是这个框架：键盘命令照样要有（人还坐在键盘前面）
    void run(DesktopCommand command) {
      switch (command) {
        case DesktopCommand.home:
          navigationShell.goBranch(0);
        case DesktopCommand.proxies:
          navigationShell.goBranch(1);
        case DesktopCommand.subscriptions:
          navigationShell.goBranch(2);
        case DesktopCommand.rules:
          // 这个框架里规则不占底部栏，是从设置进的那一页
          context.push(AppRouter.settingsAppendRules);
        case DesktopCommand.settings:
          navigationShell.goBranch(4);
        case DesktopCommand.addSubscription:
          context.push(AppRouter.editSub);
        case DesktopCommand.openLogs:
          context.push(AppRouter.log);
        case DesktopCommand.togglePower:
          if (isDesktopPlatform && phase == ConnectionPhase.connecting) {
            // 连接中再按一次：取消这一次连接（和宽窗口的侧栏一样）
            requestCancelConnect(context);
          } else if (phase != ConnectionPhase.connecting && phase != ConnectionPhase.disconnecting) {
            power();
          }
        case DesktopCommand.search:
          navigationShell.goBranch(1);
          WidgetsBinding.instance.addPostFrameCallback((_) => proxiesSearchRequest.value++);
          WidgetsBinding.instance.ensureVisualUpdate();
        case DesktopCommand.testLatency:
          if (navigationShell.currentIndex == 1) proxiesTestRequest.value++;
      }
    }

    return BackToHome(
      atHome: navigationShell.currentIndex == 0,
      goHome: () => navigationShell.goBranch(0),
      // 阶段变了给读屏播报一次：在哪一页按的电源键都听得到
      child: PhaseAnnouncer(
      phase: phase,
      child: _maybeShortcuts(
        run,
        AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        // 三键导航时系统栏有自己的底色：跟页面底色一致，不留一条浅灰
        systemNavigationBarColor: AppTone.of(context).page,
        systemNavigationBarContrastEnforced: false,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        // 键盘弹出时底部栏留在原位（被键盘盖住），不顶上来盖住页面里的按钮；
        // 各页自己的 Scaffold 负责给键盘让位
        resizeToAvoidBottomInset: false,
        body: WashBackground(
          phase: phase,
          origin: origin,
          child: Stack(
            children: [
              // 怎么连、上一次为什么没连上：写在底板上（页面内容的后面一层），在电源键的正上方、
              // 悬浮栏的留白之上再留 8
              Positioned(
                left: 0,
                right: 0,
                bottom: kBarClearance + inset + 8,
                child: PowerHintHost(
                  phase: phase,
                  failure: failure,
                  hasSubscription: hasSubscription,
                  onHome: navigationShell.currentIndex == 0,
                  // 页面内容最宽 600、居中，内容自己左右各留 14
                  textRight: pad.right + 14 + (contentRoom > kMobileContentMaxWidth ? (contentRoom - kMobileContentMaxWidth) / 2 : 0),
                  arrowCenterFromRight: origin.dx,
                ),
              ),
              Positioned.fill(
                // 内容滚到底部栏后面时渐渐淡出，不被底部栏一刀切断。
                // 遮罩只作用于内容，不碰底色：底色（WashBackground）在连接时有自己的扩散动画，
                // 用一条页面色的渐变盖上去会在过渡期间露出色带
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: const [Colors.black, Colors.black, Colors.transparent],
                    stops: [0, 1 - (100 + inset) / rect.height, 1 - (26 + inset) / rect.height],
                  ).createShader(rect),
                  child: MobileShellScope(
                    // 小平板竖屏、折叠屏内屏：页面内容最宽 600、居中；底色和遮罩仍盖满整屏
                    child: MobileContent(
                      child: TabFade(index: navigationShell.currentIndex, child: navigationShell),
                    ),
                  ),
                ),
              ),
              Positioned(
                // 横屏时系统导航栏或挖孔在侧边：左右也让出安全区
                left: _margin + MediaQuery.paddingOf(context).left,
                right: _margin + MediaQuery.paddingOf(context).right,
                bottom: _margin + inset,
                // 底部栏自己一层：换页、电源键转圈时只重画它，不带着底色和页面的遮罩一起重画
                child: RepaintBoundary(
                  child: _BarRetreat(
                  child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _barMaxWidth),
                    child: FloatingBar(
                      index: navigationShell.currentIndex,
                      onDestination: (index) => navigationShell.goBranch(
                        index,
                        // 支持点击当前 Tab 回到顶部
                        initialLocation: index == navigationShell.currentIndex,
                      ),
                      phase: phase,
                      hasSubscription: hasSubscription,
                      onPower: power,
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
      ),
    );
  }

  /// 桌面平台上听键盘命令；手机上原样返回。
  Widget _maybeShortcuts(ValueChanged<DesktopCommand> run, Widget child) =>
      isDesktopPlatform ? DesktopShortcuts(onCommand: run, child: child) : child;
}

/// 系统返回键：不在主页时先回主页；已经在主页时不拦，交给系统（退出到桌面）。
///
/// 触控平台的两个主框架（底部栏、侧栏）共用。桌面平台没有系统返回键，原样返回 [child]。
/// 用 canPop 而不是在回调里判断：Android 的预测性返回按它决定返回键交不交给 App。
class BackToHome extends StatelessWidget {
  const BackToHome({super.key, required this.atHome, required this.goHome, required this.child});

  /// 现在看的是不是主页。
  final bool atHome;

  /// 回到主页。
  final VoidCallback goHome;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (isDesktopPlatform) return child;
    return PopScope(
      canPop: atHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) goHome();
      },
      child: child,
    );
  }
}

/// 切到另一个页面时，新页面 160ms 淡入。
class TabFade extends StatefulWidget {
  const TabFade({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<TabFade> createState() => TabFadeState();
}

class TabFadeState extends State<TabFade> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
    value: 1,
  );

  @override
  void didUpdateWidget(TabFade oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index && !MediaQuery.disableAnimationsOf(context)) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(opacity: _c, child: widget.child);
}

/// 打开二级页面（添加订阅、全局设置等）时，底部栏往下退出去；返回时回来。
///
/// 跟着这一页的「被盖住」动画走，所以和二级页面进来、出去是同一个节奏。
class _BarRetreat extends StatefulWidget {
  const _BarRetreat({required this.child});

  final Widget child;

  @override
  State<_BarRetreat> createState() => _BarRetreatState();
}

class _BarRetreatState extends State<_BarRetreat> {
  Animation<double>? _covered;
  CurvedAnimation? _curve;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final covered = ModalRoute.of(context)?.secondaryAnimation;
    if (covered == _covered) return;
    // 曲线对象在父动画上挂着监听：只在父动画换了的时候重建，并释放旧的
    _curve?.dispose();
    _covered = covered;
    _curve = covered == null
        ? null
        : CurvedAnimation(parent: covered, curve: Motion.slide, reverseCurve: Motion.slide.flipped);
  }

  @override
  void dispose() {
    _curve?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curve = _curve;
    if (curve == null || MediaQuery.disableAnimationsOf(context)) return widget.child;
    return SlideTransition(
      position: Tween(begin: Offset.zero, end: const Offset(0, 1.5)).animate(curve),
      child: widget.child,
    );
  }
}
