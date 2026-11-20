import 'package:flutter/foundation.dart';

/// 现在是不是桌面平台（Windows、macOS、Linux）。
///
/// 键盘快捷键、鼠标右键菜单、节点搜索这些桌面上的能力跟着平台走，不跟着窗口宽度走：
/// 把窗口拖窄以后人还是坐在键盘和鼠标前面。
bool get isDesktopPlatform =>
    !kIsWeb &&
    switch (defaultTargetPlatform) {
      TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux => true,
      _ => false,
    };
