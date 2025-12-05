import 'package:clash_sing_app/src/ui/add_sub/mobile/add_subscription_page_mobile.dart';
import 'package:flutter/material.dart';

import '../widgets/responsive_layout.dart';

class AddSubscriptionPage extends StatelessWidget {
  final int? profileId;
  const AddSubscriptionPage({required this.profileId, super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: AddSubscriptionPageMobile(profileId: profileId,),
      desktopUI: null,
    );
  }
}
