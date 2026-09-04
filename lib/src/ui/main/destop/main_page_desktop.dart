import 'package:clash_sing_app/generated/app_localizations.dart';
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
            destinations: [
              NavigationRailDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: Text(S.of(context).homepage, style: Theme.of(context).textTheme.titleMedium),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.dns_outlined),
                selectedIcon: Icon(Icons.dns),
                label: Text(
                  S.of(context).outbounds,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.subscriptions_outlined),
                selectedIcon: Icon(Icons.subscriptions),
                label: Text(
                  S.of(context).subscriptions,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.rule_folder_outlined),
                selectedIcon: Icon(Icons.rule_folder),
                label: Text(
                  S.of(context).appendRules,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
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
