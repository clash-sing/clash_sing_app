import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/subs_page_mobile.dart';
import 'tv/subs_page_tv.dart';

class SubsPage extends StatelessWidget {
  const SubsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ResponsiveLayout(
      mobileUI: SubsPageMobile(),
      desktopUI: null,
      tvUI: SubsPageTv(),
    );
  }
}
