import 'package:flutter/material.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/custom_rules_page_mobile.dart';

class CustomRulesPage extends StatelessWidget {
  const CustomRulesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: CustomRulesPageMobile(),
      desktopUI: null,
    );
  }
}
