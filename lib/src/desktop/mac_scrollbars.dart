import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Mac 的系统设置「显示滚动条」现在是不是「始终」（选「自动」、接着鼠标时也算）。由原生侧给，
/// 改了设置、插拔鼠标时跟着变。别的平台一直是 false，没有用到。
final ValueNotifier<bool> macScrollbarsAlwaysShown = ValueNotifier(false);

/// 内容放不下时，滚动条要不要停着也画出来，给 [ScrollbarThemeData.thumbVisibility]。
///
/// Windows 上要：默认只在滚动、悬停时出现，看不出下面还有。Mac 上不管（返回 null，用外面主题里的）：
/// 停着时有没有滚动条由系统设置决定，见 [macScrollbarsAlwaysShown]。
WidgetStateProperty<bool>? get overflowThumbVisibility =>
    defaultTargetPlatform == TargetPlatform.macOS ? null : const WidgetStatePropertyAll(true);
