import 'dart:io' as io;

/// 当前平台是否需要初始化 sing-box 内核插件。
///
/// 目前 Android、Windows 与 macOS 提供可用的内核实现；iOS 原生侧仍是 stub，
/// Linux 暂未接入。在无实现的平台调用 `FlutterSingBox.init()` 会抛
/// MissingPluginException 并中断启动链（runApp 不会执行）。
///
/// 使用平台白名单而非黑名单，新增平台默认跳过初始化，避免再次阻塞启动。
/// [isAndroid] / [isWindows] / [isMacOS] 仅供单测注入，缺省读取 [io.Platform]。
bool shouldInitKernel({bool? isAndroid, bool? isWindows, bool? isMacOS}) {
  final android = isAndroid ?? io.Platform.isAndroid;
  final windows = isWindows ?? io.Platform.isWindows;
  final macOS = isMacOS ?? io.Platform.isMacOS;
  return android || windows || macOS;
}
