import 'dart:io' as io;

import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart' show DesktopCommand;
import 'package:clash_sing_app/src/desktop/mac_edit_menu.dart';
import 'package:clash_sing_app/src/desktop/mac_menu_titles.dart' show macPowerTitle;
import 'package:clash_sing_app/src/desktop/mac_scrollbars.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// macOS 宿主原生桥接（`com.clashsing.desktop`）：
/// - `SMAppService.mainApp` 开机自启状态读写；
/// - 识别系统登录项静默启动（`keyAELaunchedAsLogInItem` / `--autostart`）；
/// - 响应顶部原生菜单里应用自己的几项（设置、添加订阅、使用帮助），菜单的文字也由这里给；
/// - 系统的「显示滚动条」设置（见 [macScrollbarsAlwaysShown]）；
/// - 配合 `AppDelegate.applicationShouldTerminate` 的 `.terminateLater` 异步清理退出。
class MacDesktopChannel {
  MacDesktopChannel._();

  static final MacDesktopChannel instance = MacDesktopChannel._();

  static const MethodChannel _channel = MethodChannel('com.clashsing.desktop');

  Future<void> Function()? _onOpenSettings;
  Future<void> Function()? _onAddSubscription;
  Future<void> Function()? _onOpenHelp;
  Future<Map<String, Object?>?> Function()? _onPrepareForTerminate;
  bool _attached = false;
  int _mainWindowAddress = 0;
  final Map<String, String> _menuTitles = {};
  /// 界面说能点的命令，和上一次送出去的（少了 [_powerEnabled] 不许的那一个）。
  List<String> _availableCommands = const [];
  List<String>? _menuCommands;
  bool _powerEnabled = true;
  bool? _titleBarDark;
  Future<void> Function(DesktopCommand command)? _onMenuCommand;

  /// 主 `NSWindow*` 原生地址（供隐藏启动时 `DesktopWindow` 兜底绑定原生句柄）。
  int get mainWindowAddress => _mainWindowAddress;

  /// 注册原生侧回推事件监听（仅 macOS 生效）。
  void attach({
    required Future<void> Function() onOpenSettings,
    required Future<void> Function() onAddSubscription,
    required Future<void> Function() onOpenHelp,
    required Future<void> Function(DesktopCommand command) onMenuCommand,
    required Future<Map<String, Object?>?> Function() onPrepareForTerminate,
  }) {
    if (!io.Platform.isMacOS) return;
    _onOpenSettings = onOpenSettings;
    _onAddSubscription = onAddSubscription;
    _onOpenHelp = onOpenHelp;
    _onMenuCommand = onMenuCommand;
    _onPrepareForTerminate = onPrepareForTerminate;
    if (_attached) return;
    _attached = true;
    _channel.setMethodCallHandler(handleCall);
  }

  @visibleForTesting
  Future<dynamic> handleCall(MethodCall call) async {
    switch (call.method) {
      case 'onOpenSettings':
        await _onOpenSettings?.call();
        return null;
      case 'onAddSubscription':
        await _onAddSubscription?.call();
        return null;
      case 'onOpenHelp':
        await _onOpenHelp?.call();
        return null;
      case 'onMenuCommand':
        await _onMenuCommand?.call(DesktopCommand.values.byName(call.arguments as String));
        return null;
      case 'onEditMenu':
        MacEditCommand.values.byName(call.arguments as String).run();
        return null;
      case 'onScrollbarsAlwaysShown':
        macScrollbarsAlwaysShown.value = call.arguments == true;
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

  /// 读一次系统的「显示滚动条」；之后变了由原生侧通知。
  Future<void> syncScrollbars() async {
    if (!io.Platform.isMacOS) return;
    try {
      macScrollbarsAlwaysShown.value = await _channel.invokeMethod<bool>('getScrollbarsAlwaysShown') ?? false;
    } catch (e) {
      AppLogger.w('读取 macOS 滚动条设置失败: $e');
    }
  }

  /// 顶部菜单换成 [titles] 里的写法（见 `macMenuTitles`、`macPowerTitle`），没写到的项不动。
  /// 每一项都和上一次一样时什么都不做。
  Future<void> setMenuTitles(Map<String, String> titles) async {
    if (!io.Platform.isMacOS || titles.entries.every((e) => _menuTitles[e.key] == e.value)) return;
    _menuTitles.addAll(titles);
    try {
      await _channel.invokeMethod<void>('setMenuTitles', titles);
    } catch (e) {
      // 没换成：下次同样的文字再送一遍
      titles.keys.forEach(_menuTitles.remove);
      AppLogger.w('设置 macOS 菜单文字失败: $e');
    }
  }

  /// 菜单里应用自己的命令，[names]（[DesktopCommand] 的名字）能点，别的是灰的。
  Future<void> setMenuCommands(List<String> names) {
    _availableCommands = names;
    return _sendMenuCommands();
  }

  /// 「文件」里连接那一项：写 [label]，[enabled] 是 false 时是灰的。
  ///
  /// 由 TrayBinding 按连接状态直接送，不等界面重建：窗口收起时没有帧，而菜单这时还在用。
  Future<void> setMenuPower(String label, {required bool enabled}) async {
    _powerEnabled = enabled;
    await setMenuTitles(macPowerTitle(label));
    await _sendMenuCommands();
  }

  Future<void> _sendMenuCommands() async {
    final names = [
      for (final name in _availableCommands)
        if (_powerEnabled || name != DesktopCommand.togglePower.name) name,
    ];
    if (!io.Platform.isMacOS || listEquals(names, _menuCommands)) return;
    _menuCommands = names;
    try {
      await _channel.invokeMethod<void>('setMenuCommands', names);
    } catch (e) {
      _menuCommands = null;
      AppLogger.w('设置 macOS 菜单能点的命令失败: $e');
    }
  }

  /// 标题栏算深色还是浅色：系统按它画左上角的三个按钮。和上一次一样时什么都不做。
  Future<void> setTitleBarDark(bool dark) async {
    if (!io.Platform.isMacOS || dark == _titleBarDark) return;
    _titleBarDark = dark;
    try {
      await _channel.invokeMethod<void>('setTitleBarDark', dark);
    } catch (e) {
      _titleBarDark = null;
      AppLogger.w('设置 macOS 标题栏深浅失败: $e');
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
