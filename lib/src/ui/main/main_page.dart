import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/main_page_mobile.dart';

class MainPage extends StatelessWidget {
  final Widget child;
  const MainPage({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: MainPageMobile(child: child),
      desktopUI: null,
    );
  }
}

