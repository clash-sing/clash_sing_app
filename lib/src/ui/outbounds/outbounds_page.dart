import 'package:flutter/material.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/outbounds_page_mobile.dart';

@Deprecated('Use ProxiesPage instead')
class OutboundsPage extends StatelessWidget {
  const OutboundsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(mobileUI: OutboundsPageMobile(), desktopUI: null);
  }
}
