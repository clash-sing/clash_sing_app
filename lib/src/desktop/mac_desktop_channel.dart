import 'dart:io' as io;

import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:flutter/services.dart';

/// macOS 宿主原生桥接（`com.clashsing.desktop`）：
/// - `SMAppService.mainApp` 开机自启状态读写；
/// - 识别系统登录项静默启动（`keyAELaunchedAsLogInItem` / `--autostart`）；
/// - 响应顶部原生菜单 `Settings… (⌘,)`；
/// - 配合 `AppDelegate.applicationShouldTerminate` 的 `.terminateLater` 异步清理退出。
class MacDesktopChannel {
  MacDesktopChannel._();

  static final MacDesktopChannel instance = MacDesktopChannel._();

  static const MethodChannel _channel = MethodChannel('com.clashsing.desktop');

  Future<void> Function()? _onOpenSettings;
  Future<Map<String, Object?>?> Function()? _onPrepareForTerminate;
  bool _attached = false;
  int _mainWindowAddress = 0;

  /// 主 `NSWindow*` 原生地址（供隐藏启动时 `DesktopWindow` 兜底绑定原生句柄）。
  int get mainWindowAddress => _mainWindowAddress;

  /// 注册原生侧回推事件监听（仅 macOS 生效）。
  void attach({
    required Future<void> Function() onOpenSettings,
    required Future<Map<String, Object?>?> Function() onPrepareForTerminate,
  }) {
    if (!io.Platform.isMacOS) return;
    _onOpenSettings = onOpenSettings;
    _onPrepareForTerminate = onPrepareForTerminate;
    if (_attached) return;
    _attached = true;
    _channel.setMethodCallHandler(_handleCall);
  }

  Future<dynamic> _handleCall(MethodCall call) async {
    switch (call.method) {
      case 'onOpenSettings':
        await _onOpenSettings?.call();
        return null;
      case 'prepareForTerminate':
        return await _onPrepareForTerminate?.call();
      default:
        return null;
    }
  }

  /// 读取 macOS 启动状态：当前开机自启开关是否启用 + 本次是否为系统登录项启动。
  Future<({bool autoStartEnabled, bool launchedAsLoginItem})> getStartupInfo() async {
    if (!io.Platform.isMacOS) {
      return (autoStartEnabled: false, launchedAsLoginItem: false);
    }
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>('getStartupInfo');
      final addr = map?['mainWindowAddress'];
      if (addr is int) _mainWindowAddress = addr;
      return (
        autoStartEnabled: map?['autoStartEnabled'] == true,
        launchedAsLoginItem: map?['launchedAsLoginItem'] == true,
      );
    } catch (e) {
      AppLogger.w('读取 macOS 启动信息失败: $e');
      return (autoStartEnabled: false, launchedAsLoginItem: false);
    }
  }

  /// 查询 `SMAppService.mainApp` 当前是否处于启用态。
  Future<bool> getAutoStartEnabled() async {
    if (!io.Platform.isMacOS) return false;
    try {
      return await _channel.invokeMethod<bool>('getAutoStartEnabled') ?? false;
    } catch (e) {
      AppLogger.w('查询 macOS 开机自启状态失败: $e');
      return false;
    }
  }

  /// 启用或关闭 `SMAppService.mainApp` 开机自启，返回系统最新真实状态。
  Future<bool> setAutoStartEnabled(bool enabled) async {
    if (!io.Platform.isMacOS) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'setAutoStartEnabled',
            {'enabled': enabled},
          ) ??
          false;
    } catch (e) {
      AppLogger.w('设置 macOS 开机自启失败 (enabled=$enabled): $e');
      return getAutoStartEnabled();
    }
  }

  /// 系统的「减弱动态效果」开没开。
  Future<bool> getReduceMotion() async => await _channel.invokeMethod<bool>('getReduceMotion') ?? false;

  /// 唤起并激活 macOS 主窗口（配合托盘菜单点击「显示窗口」从后台/隐藏态切到前台）。
  Future<void> showWindow() async {
    if (!io.Platform.isMacOS) return;
    try {
      await _channel.invokeMethod<void>('showWindow');
    } catch (e) {
      AppLogger.w('调用 macOS showWindow 失败: $e');
    }
  }

  /// 通知原生侧已完成退出前清理，立即终止进程（不触发 `.terminateLater` 二次等待）。
  Future<bool> terminateNow() async {
    if (!io.Platform.isMacOS) return false;
    try {
      await _channel.invokeMethod<void>('terminateNow');
      return true;
    } catch (e) {
      AppLogger.w('调用 macOS terminateNow 失败: $e');
      return false;
    }
  }
}
