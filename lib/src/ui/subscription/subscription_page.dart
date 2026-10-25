import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/subscription_page_mobile.dart';

class SubscriptionPage extends StatelessWidget {
  final int? profileId;
  const SubscriptionPage({required this.profileId, super.key});

  @override
  Widget build(BuildContext context) {
    // 页面级 Cubit：进入页面创建、退出时自动 close
    return BlocProvider(
      create: (_) => AddSubscriptionCubit(),
      child: ResponsiveLayout(
        mobileUI: SubscriptionPageMobile(profileId: profileId),
        desktopUI: null,
      ),
    );
  }
}
