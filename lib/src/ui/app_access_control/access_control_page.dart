import 'package:clash_sing_app/src/ui/app_access_control/mobile/access_control_page_mobile.dart';
import 'package:flutter/material.dart';

import '../widgets/responsive_layout.dart';

class AccessControlPage extends StatelessWidget {
  const AccessControlPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: AccessControlPageMobile(),
      desktopUI: null,
    );
  }
}
