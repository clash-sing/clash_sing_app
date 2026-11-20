import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart' show proxiesSearchRequest, proxiesTestRequest;
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/main/mobile/main_page_mobile.dart';
import 'package:clash_sing_app/src/ui/main/mobile/phase_announcer.dart';
import 'package:clash_sing_app/src/ui/main/mobile/wash_background.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面（宽窗口）的主框架：左边是侧栏（见 [DesktopSidebar]），右边是页面。
///
/// 页面用的是和手机同一批；差别在框架：导航从底部栏换成侧栏，电源键跟着进了侧栏，
/// 所以每一页都在。页面底色由这里统一画（连上时品牌色从电源键铺开，盖满整窗，
/// 侧栏一起换色）。
class MainPageDesktop extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  const MainPageDesktop({required this.navigationShell, super.key});

  /// 单列的页面（主页、订阅、附加规则、设置）最宽这么多，靠着侧栏排。
  /// 拼块拉满整窗的话，左边的字和右边的箭头、开关隔着一千多像素，对不上是哪一行的。
  static const double contentMaxWidth = 640;

  /// 节点页在第几个分支：它是多列的格子，用满宽度。
  static const int _proxiesBranch = 1;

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
        ? connectionPhaseOf(proxyState, hasError: failure != null)
        : ConnectionPhase.idle;
    final index = navigationShell.currentIndex;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final width = MediaQuery.sizeOf(context).width;
    // 底色从电源键铺开：WashBackground 要的是电源键中心离右边、下边的距离
    final pad = MediaQuery.paddingOf(context);
    final fromStart = DesktopSidebar.powerCenter.dx + (rtl ? pad.right : pad.left);
    final origin = Offset(rtl ? fromStart : width - fromStart, DesktopSidebar.powerCenter.dy + pad.bottom);

    void power() {
      if (!hasSubscription) {
        context.push(AppRouter.editSub);
      } else if (phase == ConnectionPhase.connected) {
        requestDisconnect(context);
      } else if (phase == ConnectionPhase.idle || phase == ConnectionPhase.failed) {
        requestConnect(context);
      }
    }

    void run(DesktopCommand command) {
      final branch = command.branch;
      if (branch != null) return navigationShell.goBranch(branch, initialLocation: branch == index);
      switch (command) {
        case DesktopCommand.addSubscription:
          context.push(AppRouter.editSub);
        case DesktopCommand.openLogs:
          context.push(AppRouter.log);
        case DesktopCommand.togglePower:
          power();
        case DesktopCommand.searchProxies:
          if (index == _proxiesBranch) {
            proxiesSearchRequest.value++;
          } else {
            // 先换到节点页，等它排完这一帧，搜索框才在
            navigationShell.goBranch(_proxiesBranch);
            WidgetsBinding.instance.addPostFrameCallback((_) => proxiesSearchRequest.value++);
            WidgetsBinding.instance.ensureVisualUpdate();
          }
        case DesktopCommand.testLatency:
          // 只在节点页上测：别的页上看不到结果
          if (index == _proxiesBranch) proxiesTestRequest.value++;
        default:
          break;
      }
    }

    // 阶段变了给读屏播报一次：在哪一页按的电源键都听得到
    return PhaseAnnouncer(
      phase: phase,
      child: DesktopShortcuts(
        onCommand: run,
        child: Scaffold(
        backgroundColor: Colors.transparent,
        body: WashBackground(
          phase: phase,
          origin: origin,
          child: Row(
            children: [
              // 侧栏自己一层：换页、电源键转圈时只重画它
              RepaintBoundary(
                child: DesktopSidebar(
                  index: index,
                  onDestination: (i) => navigationShell.goBranch(
                    i,
                    // 点当前这一项回到这一页的起点
                    initialLocation: i == index,
                  ),
                  phase: phase,
                  hasSubscription: hasSubscription,
                  onPower: power,
                  onLogs: () => context.push(AppRouter.log),
                ),
              ),
              Expanded(
                child: DesktopShellScope(
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: index == _proxiesBranch ? double.infinity : contentMaxWidth,
                      ),
                      child: TabFade(index: index, child: navigationShell),
                    ),
                  ),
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
