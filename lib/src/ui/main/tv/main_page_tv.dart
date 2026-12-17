import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// TV 主框架：没有导航栏，主屏（branch 0）是唯一入口，其余分支是从主屏打开的子页。
///
/// 电视上常驻的侧栏会占掉一块屏幕，还要多按一下才能离开它；日常只做「连上、换节点、换订阅」，
/// 主屏把这几件事直接摆出来，子页按返回键回主屏，这是遥控器上最自然的来回。
///
/// - 返回键：在子页时拦下，回主屏；在主屏时不拦，交给系统（退出 App）。子页里自己推入的
///   页面（例如进阶配置）由所在分支的 Navigator 先处理，退回到分支根页之后才轮到这里。
/// - 焦点：内容区包 [TvFocusScope]，按分支记住离开前的焦点——从子页回主屏，焦点回到打开它的
///   那一行；第一次打开的子页，焦点落在页面标出的默认项上（见 [TvDefaultFocus]）。
class MainPageTv extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  const MainPageTv({required this.navigationShell, super.key});

  @override
  Widget build(BuildContext context) {
    final atHome = navigationShell.currentIndex == 0;
    return PopScope<Object?>(
      key: const ValueKey('tv-shell-back'),
      canPop: atHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) navigationShell.goBranch(0);
      },
      child: Scaffold(
        backgroundColor: const Color(0x00000000),
        body: TvFocusScope(activeKey: navigationShell.currentIndex, child: navigationShell),
      ),
    );
  }
}
