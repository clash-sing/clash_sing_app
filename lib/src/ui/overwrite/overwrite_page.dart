import 'package:flutter/widgets.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/overwrite_page_mobile.dart';

class OverwritePage extends StatelessWidget {
  const OverwritePage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ResponsiveLayout(
      mobileUI: OverwritePageMobile(),
      desktopUI: null,
    );
  }
}