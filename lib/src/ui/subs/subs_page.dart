import 'package:material_ui/material_ui.dart';

import '../../desktop/desktop_platform.dart';
import '../widgets/responsive_layout.dart';
import 'desktop/subs_page_desktop.dart';
import 'mobile/subs_page_mobile.dart';
import 'tv/subs_page_tv.dart';

class SubsPage extends StatelessWidget {
  const SubsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      // 按平台分，不按窗口多宽：鼠标操作的平台上窗口再窄也是表格
      mobileUI: isDesktopPlatform ? const SubsPageDesktop() : const SubsPageMobile(),
      desktopUI: null,
      tvUI: const SubsPageTv(),
    );
  }
}
