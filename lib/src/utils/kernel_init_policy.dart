import 'dart:io' as io;

/// 当前平台是否需要初始化 sing-box 内核插件。
///
/// 目前只有 Android 与 Windows 提供可用的内核实现；iOS 原生侧仍是 stub，
/// macOS 未实现。在无实现的平台调用 `FlutterSingBox.init()` 会抛
/// MissingPluginException 并中断启动链（runApp 不会执行）。
///
/// 使用平台白名单而非黑名单，新增平台默认跳过初始化，避免再次阻塞启动。
/// [isAndroid] / [isWindows] 仅供单测注入，缺省读取 [io.Platform]。
bool shouldInitKernel({bool? isAndroid, bool? isWindows}) {
  final android = isAndroid ?? io.Platform.isAndroid;
  final windows = isWindows ?? io.Platform.isWindows;
  return android || windows;
}
