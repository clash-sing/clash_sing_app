import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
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
    final desktop = MainPageDesktop(navigationShell: navigationShell);
    return ResponsiveLayout(
      // 鼠标操作的平台上窗口拖窄了仍是带侧栏的框架（侧栏收成图标），不换成手机的底部栏
      mobileUI: isDesktopPlatform ? desktop : MainPageMobile(navigationShell: navigationShell),
      desktopUI: desktop,
      tvUI: MainPageTv(navigationShell: navigationShell),
    );
  }
}
