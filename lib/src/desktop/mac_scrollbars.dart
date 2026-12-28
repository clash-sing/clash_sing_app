import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Mac 的系统设置「显示滚动条」现在是不是「始终」（选「自动」、接着鼠标时也算）。由原生侧给，
/// 改了设置、插拔鼠标时跟着变。别的平台一直是 false，没有用到。
final ValueNotifier<bool> macScrollbarsAlwaysShown = ValueNotifier(false);

/// 内容放不下时，滚动条要不要停着也画出来，给 [ScrollbarThemeData.thumbVisibility]。
///
/// Windows 上要：默认只在滚动、悬停时出现，看不出下面还有。Mac 上不管（返回 null）：
/// 停着时有没有滚动条由系统设置决定，见 [AppScrollBehavior]。
WidgetStateProperty<bool>? get overflowThumbVisibility =>
    defaultTargetPlatform == TargetPlatform.macOS ? null : const WidgetStatePropertyAll(true);

/// Mac 上的滚动条照系统的「显示滚动条」（见 [macScrollbarsAlwaysShown]），别的和默认一样。
///
/// 写在滚动条自己身上，不写在主题里：主题变了，停着的滚动条要等下一次滚动才跟着变。
class AppScrollBehavior extends MaterialScrollBehavior {
  const AppScrollBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) {
    if (defaultTargetPlatform != TargetPlatform.macOS || axisDirectionToAxis(details.direction) == Axis.horizontal) {
      return super.buildScrollbar(context, child, details);
    }
    return ValueListenableBuilder(
      valueListenable: macScrollbarsAlwaysShown,
      builder: (context, always, child) =>
          Scrollbar(controller: details.controller, thumbVisibility: always ? true : null, child: child!),
      child: child,
    );
  }
}
