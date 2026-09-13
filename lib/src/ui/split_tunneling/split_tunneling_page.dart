import 'package:clash_sing_app/src/ui/split_tunneling/desktop/split_tunneling_page_desktop.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/split_tunneling_page_mobile.dart';

class SplitTunnelingPage extends StatelessWidget {
  const SplitTunnelingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: SplitTunnelingPageMobile(),
      desktopUI: SplitTunnelingPageDesktop(),
    );
  }
}
