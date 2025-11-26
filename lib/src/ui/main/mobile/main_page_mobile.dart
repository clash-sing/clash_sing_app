import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/material.dart';

class MainPageMobile extends StatefulWidget {
  const MainPageMobile({super.key});

  @override
  State<MainPageMobile> createState() => _MainPageMobileState();
}

class _MainPageMobileState extends State<MainPageMobile> {
  int _currentIndex = 0;

  late List<Widget> _pages;
  @override
  void initState() {
    super.initState();
  }

  @override
  Widget build(BuildContext context) {
    _pages = [
      Center(child: Text(S.of(context).homePage)),
      Center(child: Text(S.of(context).subscription)),
      Center(child: Text(S.of(context).settings)),
    ];
    return Scaffold(
      body: _pages[_currentIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (int index) {
          setState(() {
            _currentIndex = index;
          });
        },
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
