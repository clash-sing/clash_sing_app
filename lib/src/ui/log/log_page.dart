import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/ui/log/mobile/log_page_mobile.dart';
import 'package:clash_sing_app/src/ui/log/tv/log_page_tv.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/responsive_layout.dart';

class LogPage extends StatelessWidget {
  const LogPage({super.key, this.cubit});

  /// 由外面拿着的那一份（平板的主框架：侧栏要知道有没有日志可看），也由外面 close。
  /// 不给就由页面创建，退出时 close。
  final LogCubit? cubit;

  @override
  Widget build(BuildContext context) {
    final content = ResponsiveLayout(
      mobileUI: LogPageMobile(),
      desktopUI: null,
      tvUI: LogPageTv(),
    );
    if (cubit != null) {
      return BlocProvider<LogCubit>.value(value: cubit!, child: content);
    }
    // 桌面上用应用拿着的那一份：连上就开始收，离开这一页也留着（见 DesktopLog）
    if (isDesktopPlatform) return BlocProvider<LogCubit>.value(value: DesktopLog.cubit, child: content);
    // 页面级 Cubit：进入页面创建、退出时自动 close（取消日志流订阅）
    return BlocProvider(create: (_) => LogCubit(), child: content);
  }
}
