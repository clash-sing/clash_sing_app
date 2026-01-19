import 'package:flutter/material.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/edit_sub_page_mobile.dart';

class AddSubscriptionPage extends StatelessWidget {
  final int? profileId;
  const AddSubscriptionPage({required this.profileId, super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: EditSubPageMobile(profileId: profileId,),
      desktopUI: null,
    );
  }
}
