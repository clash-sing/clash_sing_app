import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:window_manager/window_manager.dart';
import 'package:flutter/foundation.dart';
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
      mobileUI: _macTitleInset(context, MainPageMobile(navigationShell: navigationShell)),
      desktopUI: MainPageDesktop(navigationShell: navigationShell),
      tvUI: MainPageTv(navigationShell: navigationShell),
    );
  }
}

/// macOS 上窗口没有独立的标题栏。窄窗口走手机框架时没有侧栏：顶上留一条给红黄绿三个按钮，
/// 这一条能拖动窗口。别的平台原样返回（Windows 的顶条包在应用最外层，见 main.dart）。
Widget _macTitleInset(BuildContext context, Widget child) {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.macOS) return child;
  return ColoredBox(
    color: AppTone.of(context).page,
    child: Column(
      children: [
        const DragToMoveArea(child: SizedBox(height: 28, width: double.infinity)),
        Expanded(child: child),
      ],
    ),
  );
}

