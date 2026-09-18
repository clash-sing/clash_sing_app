import 'package:clash_sing_app/src/ui/proxies/mobile/proxies_page_mobile.dart';
import 'package:clash_sing_app/src/ui/proxies/tv/proxies_page_tv.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';

class ProxiesPage extends StatelessWidget {
  const ProxiesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ResponsiveLayout(
      mobileUI: ProxiesPageMobile(),
      desktopUI: null,
      tvUI: ProxiesPageTv(),
    );
  }
}
