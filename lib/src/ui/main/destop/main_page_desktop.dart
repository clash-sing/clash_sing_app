import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

class MainPageDesktop extends StatefulWidget {
  final StatefulNavigationShell navigationShell;
  const MainPageDesktop({required this.navigationShell, super.key});

  @override
  State<MainPageDesktop> createState() => _MainPageDesktopState();
}

class _MainPageDesktopState extends State<MainPageDesktop> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            backgroundColor: Theme.of(context).colorScheme.surfaceBright,
            leading: Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: Row(
                children: [
                  SvgPicture.asset('assets/images/logo.svg', width: 40, height: 40),
                  const SizedBox(width: 8),
                  Text(
                    S.of(context).appTitle,
                    style: Theme.of(
                      context,
                    ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            // 扩展模式：图标在左、标签在右
            extended: true,
            minExtendedWidth: 180,
            selectedIndex: widget.navigationShell.currentIndex,
            onDestinationSelected: (index) {
              widget.navigationShell.goBranch(
                index,
                // 支持点击当前 Tab 回到顶部
                initialLocation: index == widget.navigationShell.currentIndex,
              );
            },
            // 图标和手机竖屏底部栏用同一套（手机横放时走的是这个布局，图标不能换一套）
            destinations: [
              NavigationRailDestination(
                icon: Icon(CsIcons.home),
                selectedIcon: Icon(CsIconsFilled.home),
                label: Text(S.of(context).homepage, style: Theme.of(context).textTheme.titleMedium),
              ),
              NavigationRailDestination(
                icon: Icon(CsIcons.public),
                selectedIcon: Icon(CsIconsFilled.public),
                label: Text(
                  S.of(context).outbounds,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              NavigationRailDestination(
                icon: Icon(CsIcons.bookmark),
                selectedIcon: Icon(CsIconsFilled.bookmark),
                label: Text(
                  S.of(context).subscriptions,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              NavigationRailDestination(
                icon: Icon(CsIcons.playlistAdd),
                selectedIcon: Icon(CsIconsFilled.playlistAdd),
                label: Text(
                  S.of(context).appendRules,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              NavigationRailDestination(
                icon: Icon(CsIcons.settings),
                selectedIcon: Icon(CsIconsFilled.settings),
                label: Text(S.of(context).settings, style: Theme.of(context).textTheme.titleMedium),
              ),
            ],
          ),
          Expanded(child: widget.navigationShell),
        ],
      ),
    );
  }
}
