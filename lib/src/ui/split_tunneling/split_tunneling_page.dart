import 'package:clash_sing_app/src/blocs/split_tunneling/split_tunneling_cubit.dart';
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
        desktopUI: SplitTunnelingPageDesktop(),
      ),
    );
  }
}
