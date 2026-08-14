import 'package:clash_sing_app/src/ui/global_settings/mobile/global_settings_page_mobile.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';

class GlobalSettingsPage extends StatelessWidget {
  const GlobalSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ResponsiveLayout(
      mobileUI: GlobalSettingsPageMobile(),
      desktopUI: null,
    );
  }
}