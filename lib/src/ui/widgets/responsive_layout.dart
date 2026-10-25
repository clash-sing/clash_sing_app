import 'package:flutter/widgets.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';

/// 跨形态布局分发：tvUI（设备形态检测）优先于 mobile/desktop（宽度断点）。
///
/// TV 屏宽必然命中 desktop 断点，故必须先判 TV；未提供 tvUI 的 feature
/// 自动回退现有分支，支持按 feature 渐进交付。
///
/// 形态来自 [TvDetectService.instance]（启动时一次性探测），无状态，
/// 因此本组件为普通 StatelessWidget，不再依赖 riverpod。
class ResponsiveLayout extends StatelessWidget {
  final Widget mobileUI;
  final Widget? desktopUI;
  final Widget? tvUI;

  const ResponsiveLayout({
    super.key,
    required this.mobileUI,
    this.desktopUI,
    this.tvUI,
  });

  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < desktopBreakpoint;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= desktopBreakpoint;

  @override
  Widget build(BuildContext context) {
    if (TvDetectService.instance.isTv) {
      final tv = tvUI;
      if (tv != null) return tv;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < desktopBreakpoint) {
          return mobileUI;
        } else {
          return desktopUI ?? mobileUI;
        }
      },
    );
  }
}
