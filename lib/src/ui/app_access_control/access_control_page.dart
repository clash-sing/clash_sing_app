import 'package:flutter/material.dart';

import '../widgets/responsive_layout.dart';

class AccessControlPage extends StatelessWidget {
  const AccessControlPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: AccessControlPage(),
      desktopUI: null,
    );
  }
}
