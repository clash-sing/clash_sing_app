import 'package:clash_sing_app/src/blocs/split_tunneling/split_tunneling_cubit.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/ui/split_tunneling/desktop/split_tunneling_page_desktop.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';
import 'mobile/split_tunneling_page_mobile.dart';

class SplitTunnelingPage extends StatelessWidget {
  const SplitTunnelingPage({super.key});

  @override
  Widget build(BuildContext context) {
    // 页面级 Cubit：进入页面时加载应用列表，退出时随 BlocProvider 自动 close
    return BlocProvider(
      create: (_) => SplitTunnelingCubit(),
      child: ResponsiveLayout(
        mobileUI: SplitTunnelingPageMobile(),
        // 宽屏的实现只用在桌面平台。Android 宽屏（平板横屏）也用完整的那一页，
        // 不然同一台设备转个方向就少一个功能
        desktopUI: isDesktopPlatform ? SplitTunnelingPageDesktop() : null,
      ),
    );
  }
}
