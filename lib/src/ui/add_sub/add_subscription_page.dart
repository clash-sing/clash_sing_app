import 'package:clash_sing_app/src/ui/add_sub/mobile/add_subscription_page_mobile.dart';
import 'package:flutter/material.dart';

import '../widgets/responsive_layout.dart';

class AddSubscriptionPage extends StatelessWidget {
  const AddSubscriptionPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ResponsiveLayout(
      mobileUI: AddSubscriptionPageMobile(),
      desktopUI: null,
    );
  }
}
