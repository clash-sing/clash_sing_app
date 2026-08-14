import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/subscription_page_mobile.dart';

class SubscriptionPage extends StatelessWidget {
  final int? profileId;
  const SubscriptionPage({required this.profileId, super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsiveLayout(
      mobileUI: SubscriptionPageMobile(profileId: profileId,),
      desktopUI: null,
    );
  }
}
