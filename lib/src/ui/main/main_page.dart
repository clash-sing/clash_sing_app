import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../widgets/responsive_layout.dart';
import 'destop/main_page_desktop.dart';
import 'mobile/main_page_mobile.dart';
import 'tv/main_page_tv.dart';

class MainPage extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  const MainPage({required this.navigationShell, super.key});

  @override
  Widget build(BuildContext context) {
    // 内核异常停止的错误提示已上移到 MyApp 根级 VpnErrorListener
    return ResponsiveLayout(
      mobileUI: MainPageMobile(navigationShell: navigationShell),
      desktopUI: MainPageDesktop(navigationShell: navigationShell),
      tvUI: MainPageTv(navigationShell: navigationShell),
    );
  }
}
