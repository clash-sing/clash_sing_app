import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:clash_sing_app/src/common/import_link.dart';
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
    this.importLink,
    super.key,
  });

  /// 打开后滚到「允许不安全连接」那一节（从订阅页失败行的「证书设置」进来）。
  final bool focusCertificate;

  /// 添加时预先填进链接和名称（订阅面板的一键导入）。
  final ImportLink? importLink;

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
          importLink: importLink,
        ),
        desktopUI: null,
      ),
    );
  }
}
