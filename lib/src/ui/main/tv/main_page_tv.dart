import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

/// TV 主框架：左侧导航 rail + 内容区，复用手机的 StatefulNavigationShell。
///
/// rail 入口与 shell branch 的映射：appendRules（branch 3）在 TV 上无入口。
/// 内容区包 [TvFocusScope]：进入页面自动聚焦首个可聚焦项，焦点丢失后
/// 按方向键自动恢复（rail 自身焦点不受影响）。
class MainPageTv extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  const MainPageTv({required this.navigationShell, super.key});

  /// rail 索引 → shell branch 索引（home=0, proxies=1, subs=2, settings=4）
  static const List<int> _railToShell = [0, 1, 2, 4];

  @override
  Widget build(BuildContext context) {
    // deep link 等场景 currentIndex 可能不在映射内（如 3），rail 选中回退 0
    final railIndex = _railToShell.indexOf(navigationShell.currentIndex);
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            minWidth: 96,
            labelType: NavigationRailLabelType.all,
            useIndicator: true,
            selectedIndex: railIndex < 0 ? 0 : railIndex,
            onDestinationSelected: (index) => navigationShell.goBranch(
              _railToShell[index],
              // 重复选择当前入口时回到分支初始位置
              initialLocation: _railToShell[index] == navigationShell.currentIndex,
            ),
            destinations: [
              NavigationRailDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: Text(S.of(context).homepage),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.dns_outlined),
                selectedIcon: Icon(Icons.dns),
                label: Text(S.of(context).outbounds),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.subscriptions_outlined),
                selectedIcon: Icon(Icons.subscriptions),
                label: Text(S.of(context).subscriptions),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: Text(S.of(context).settings),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: TvFocusScope(child: navigationShell)),
        ],
      ),
    );
  }
}
