import 'package:material_ui/material_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/main_page_mobile.dart';

class MainPage extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  const MainPage({required this.navigationShell, super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: MainPageMobile(navigationShell: navigationShell),
      desktopUI: null,
    );
  }
}

