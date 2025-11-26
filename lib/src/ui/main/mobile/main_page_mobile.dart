import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class MainPageMobile extends StatefulWidget {
  final Widget child;
  const MainPageMobile({required this.child, super.key});

  @override
  State<MainPageMobile> createState() => _MainPageMobileState();
}

class _MainPageMobileState extends State<MainPageMobile> {
  late int _selectedIndex;

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateSelectedIndex();
  }

  void _updateSelectedIndex() {
    final String location = GoRouterState.of(context).uri.toString();
    setState(() {
      if (location.startsWith(AppRouter.subs)) {
        _selectedIndex = 1;
      } else if (location.startsWith(AppRouter.settings)) {
        _selectedIndex = 2;
      } else {
        _selectedIndex = 0; // 默认首页
      }
    });
  }

  void _onItemTapped(int index) {
    switch (index) {
      case 0:
        context.go(AppRouter.home);
        break;
      case 1:
        context.go(AppRouter.subs);
        break;
      case 2:
        context.go(AppRouter.settings);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: widget.child,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _onItemTapped,
        destinations: [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: S.of(context).homePage,
          ),
          NavigationDestination(
            icon: Icon(Icons.subscriptions_outlined),
            selectedIcon: Icon(Icons.subscriptions),
            label: S.of(context).subscription,
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: S.of(context).settings,
          ),
        ],
      ),
    );
  }
}
