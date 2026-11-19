import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/subscription_page_mobile.dart';

class SubscriptionPage extends StatelessWidget {
  final int? profileId;

  /// 是不是从订阅页进来的（见 `AppRouter.fromSubscriptionsPage`）。
  final bool fromSubscriptionsPage;
  const SubscriptionPage({
    required this.profileId,
    this.fromSubscriptionsPage = false,
    this.focusCertificate = false,
    super.key,
  });

  /// 打开后滚到「跳过证书校验」那一节（从订阅页失败行的「证书设置」进来）。
  final bool focusCertificate;

  @override
  Widget build(BuildContext context) {
    // 页面级 Cubit：进入页面创建、退出时自动 close
    return BlocProvider(
      create: (_) => AddSubscriptionCubit(),
      child: ResponsiveLayout(
        mobileUI: SubscriptionPageMobile(
          profileId: profileId,
          fromSubscriptionsPage: fromSubscriptionsPage,
          focusCertificate: focusCertificate,
        ),
        desktopUI: null,
      ),
    );
  }
}
