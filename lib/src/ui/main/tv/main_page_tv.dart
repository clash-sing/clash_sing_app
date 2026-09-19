import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

/// TV 主框架：左侧导航 rail + 内容区，复用手机的 StatefulNavigationShell。
///
/// rail 入口与 shell branch 的映射：appendRules（branch 3）在 TV 上无入口。
/// 内容区包 [TvFocusScope]：进入页面自动聚焦首个可聚焦项，焦点丢失后
/// 按方向键自动恢复（rail 自身焦点不受影响）。
///
/// 内容区左边缘的左键由本页接管（见 [_MainPageTvState._onContentKeyEvent]）：
/// rail 位于 shell 路由的 FocusScope，而页面内容位于各 branch Navigator 自己的路由
/// FocusScope 内；框架的方向遍历只在 primaryFocus 的 nearestScope 内搜索，且路由
/// scope 的 directionalTraversalEdgeBehavior 默认为 stop（到边界即停、不向父 scope
/// 上溯），内容区按左键永远到不了 rail（其余方向同理，但 rail 在左侧，用户先撞上的
/// 是左键）。
class MainPageTv extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  const MainPageTv({required this.navigationShell, super.key});

  @override
  State<MainPageTv> createState() => _MainPageTvState();
}

class _MainPageTvState extends State<MainPageTv> {
  /// rail 索引 → shell branch 索引（home=0, proxies=1, subs=2, settings=4）
  static const List<int> _railToShell = [0, 1, 2, 4];

  /// rail 的定位锚点：接管左键时按几何在 rail 矩形内查找可聚焦入口
  final GlobalKey _railKey = GlobalKey();

  /// 当前页面在 rail 中的索引；deep link 落在未入口 branch（如 3）时回退 0
  int get _railIndex {
    final index = _railToShell.indexOf(widget.navigationShell.currentIndex);
    return index < 0 ? 0 : index;
  }

  /// 内容区左边缘的左键：把焦点交给 rail 中与当前页面对应的入口。
  ///
  /// 顺序与框架的 DirectionalFocusAction 一致——先让内容区自己按左遍历，只有内容区内
  /// 确实没有更靠左的可聚焦项时才越出到 rail。无论走哪条分支都返回 handled 截断派发，
  /// 避免框架默认 action 再遍历一次（多走一格、或回退 direction 历史）。
  KeyEventResult _onContentKeyEvent(FocusNode node, KeyEvent event) {
    if (event.logicalKey != LogicalKeyboardKey.arrowLeft) {
      return KeyEventResult.ignored;
    }
    // 与框架 SingleActivator 一致：只认按下与长按重复（遥控器长按要能连续移动）
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final primary = FocusManager.instance.primaryFocus;
    if (primary == null) return KeyEventResult.ignored;
    // 文本框内左右键是光标语义，框架约定（DirectionalFocusIntent.ignoreTextFields）
    // 也是不夺焦，这里保持一致
    if (primary.context?.findAncestorStateOfType<EditableTextState>() != null) {
      return KeyEventResult.ignored;
    }
    if (primary.focusInDirection(TraversalDirection.left)) {
      return KeyEventResult.handled;
    }
    if (!_focusRail()) return KeyEventResult.ignored;
    return KeyEventResult.handled;
  }

  /// 把焦点交给 rail 中与当前页面对应的入口，找不到入口时返回 false。
  ///
  /// NavigationRail 不暴露各 destination 的 FocusNode，只能从 shell scope 的可遍历
  /// 后代里筛出「中心落在 rail 矩形内」的节点，再按上边界排序还原 destination 顺序。
  /// 内容区在 rail 右侧（x 不重叠），因此不会误选到页面内的可聚焦项。
  bool _focusRail() {
    final railBox = _railKey.currentContext?.findRenderObject();
    if (railBox is! RenderBox || !railBox.hasSize) return false;
    final railRect = railBox.localToGlobal(Offset.zero) & railBox.size;
    final entries = FocusScope.of(context)
        .traversalDescendants
        .where((node) => railRect.contains(node.rect.center))
        .toList()
      ..sort((FocusNode a, FocusNode b) => a.rect.top.compareTo(b.rect.top));
    if (entries.isEmpty) return false;
    entries[_railIndex.clamp(0, entries.length - 1)].requestFocus();
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final navigationShell = widget.navigationShell;
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            key: _railKey,
            minWidth: 96,
            labelType: NavigationRailLabelType.all,
            useIndicator: true,
            selectedIndex: _railIndex,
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
          Expanded(
            // 只作左键接管的挂载点：不参与聚焦，也不进入方向遍历
            child: Focus(
              canRequestFocus: false,
              onKeyEvent: _onContentKeyEvent,
              child: TvFocusScope(child: navigationShell),
            ),
          ),
        ],
      ),
    );
  }
}
