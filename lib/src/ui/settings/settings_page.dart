import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/settings_page_mobile.dart';
import 'tv/settings_page_tv.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ResponsiveLayout(
      mobileUI: SettingsPageMobile(),
      desktopUI: null,
      tvUI: SettingsPageTv(),
    );
  }
}
