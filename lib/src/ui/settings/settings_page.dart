import 'package:material_ui/material_ui.dart';

import '../../desktop/desktop_platform.dart';
import '../widgets/responsive_layout.dart';
import 'desktop/settings_page_desktop.dart';
import 'mobile/settings_page_mobile.dart';
import 'tv/settings_page_tv.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      // 鼠标操作的平台不看窗口宽窄，都是一页一栏
      mobileUI: isDesktopPlatform ? const SettingsPageDesktop() : const SettingsPageMobile(),
      desktopUI: null,
      tvUI: const SettingsPageTv(),
    );
  }
}
