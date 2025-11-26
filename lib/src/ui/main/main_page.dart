import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';

import '../widgets/responsive_layout.dart';
import 'destop/main_page_desktop.dart';
import 'mobile/main_page_mobile.dart';

class MainPage extends StatelessWidget {
  const MainPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ResponsiveLayout(
      mobileUI: MainPageMobile(),
      desktopUI: MainPageDesktop(),
    );
  }
}

