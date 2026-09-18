import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

import '../../utils/snack_bar_util.dart';
import '../../vm/state_wrapper_vm.dart';
import '../widgets/responsive_layout.dart';
import 'destop/main_page_desktop.dart';
import 'mobile/main_page_mobile.dart';
import 'tv/main_page_tv.dart';

class MainPage extends ConsumerWidget {
  final StatefulNavigationShell navigationShell;
  const MainPage({required this.navigationShell, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref  ) {
    // 内核异常停止时弹出错误提示（正常停止 errMessage 为 null，不弹）
    ref.listen(stateWrapperVMProvider, (previous, next) {
      if (next.state case ProxyStopped(errMessage: final errMessage?) when errMessage.isNotEmpty) {
        SnackBarUtil.showError(errMessage);
      }
    });
    return ResponsiveLayout(
      mobileUI: MainPageMobile(navigationShell: navigationShell),
      desktopUI: MainPageDesktop(navigationShell: navigationShell),
      tvUI: MainPageTv(navigationShell: navigationShell),
    );
  }
}

