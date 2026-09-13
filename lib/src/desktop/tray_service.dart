import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/exit_proxy_service.dart';
import 'package:material_ui/material_ui.dart'; // Flutter 3.44+ 已不再导出 MenuItem,无需 hide
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// 桌面端系统托盘服务:封装托盘生命周期、窗口显隐与退出。
///
/// 仅在 Windows/macOS/Linux 桌面平台启用;移动端调用 [init] 会直接返回。
/// 单例:通过 [instance] 访问。
class TrayService with TrayListener {
  TrayService._();
  static final TrayService _instance = TrayService._();
  static TrayService get instance => _instance;
  factory TrayService() => _instance;

  static const String _iconAsset = 'assets/desktop/logo.ico';
  static const String _iconFileName = 'tray_logo.ico';
  static const String _keyShowWindow = 'show_window';
  static const String _keyExit = 'exit_app';

  bool _initialized = false;

  /// 托盘是否已成功初始化。未就绪时,关闭窗口应直接退出而非隐藏
  /// (否则窗口隐藏后无托盘图标可恢复,用户被锁在运行中的应用之外)。
  bool get isReady => _initialized;

  /// 初始化托盘(图标/tooltip/菜单)并注册事件监听。失败时降级,不抛异常。
  Future<void> init() async {
    if (_initialized) return;
    if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) return;

    try {
      trayManager.addListener(this);
      await trayManager.setIcon(await _prepareIconFile());
      await trayManager.setToolTip('Clash Sing'); // localize() 会用当前语言覆盖
      await trayManager.setContextMenu(_buildMenu());
      _initialized = true;
    } catch (e) {
      // 托盘初始化失败不应阻塞应用启动:降级为「点 X 直接退出」。
      _initialized = false;
      debugPrint('TrayService.init 失败,降级不启用托盘: $e');
    }
  }

  /// 用当前 locale 刷新 tooltip 与菜单文案。需在 MaterialApp 就绪后调用。
  Future<void> localize(S localizations) async {
    if (!_initialized) return;
    try {
      await trayManager.setToolTip(localizations.appTitle);
      await trayManager.setContextMenu(_buildMenu(localizations: localizations));
    } catch (e) {
      debugPrint('TrayService.localize 失败: $e');
    }
  }

  /// 构造托盘右键菜单。未提供 [localizations] 时使用英文兜底。
  Menu _buildMenu({S? localizations}) {
    return Menu(
      items: [
        MenuItem(
          key: _keyShowWindow,
          label: localizations?.trayShowWindow ?? 'Show Window',
        ),
        MenuItem.separator(),
        MenuItem(
          key: _keyExit,
          label: localizations?.trayExit ?? 'Exit',
        ),
      ],
    );
  }

  /// 将 asset 内的 `.ico` 释放到应用支持目录,返回文件系统路径。
  /// tray_manager 的 setIcon 仅接受文件系统路径,不能直接用 asset。
  Future<String> _prepareIconFile() async {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, _iconFileName));
    if (!file.existsSync()) {
      final data = await rootBundle.load(_iconAsset);
      await file.writeAsBytes(data.buffer.asUint8List());
    }
    return file.path;
  }

  /// 隐藏窗口到系统托盘(应用不退出)。
  Future<void> hideWindow() async {
    await windowManager.hide();
  }

  /// 恢复并聚焦窗口。
  Future<void> showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  /// 真正退出:先按设置停止代理(默认停止,见 ExitProxyService),
  /// 再销毁托盘(避免图标残留),最后销毁窗口。
  Future<void> quit() async {
    await ExitProxyService.instance.stopIfConfigured();
    if (_initialized) {
      try {
        await trayManager.destroy();
      } catch (e) {
        debugPrint('trayManager.destroy 失败: $e');
      }
    }
    await windowManager.destroy();
  }

  // ---- TrayListener 回调 ----

  @override
  void onTrayIconMouseDown() {
    // 左键单击托盘图标 → 恢复窗口。
    showWindow();
  }

  @override
  void onTrayIconRightMouseDown() {
    // 右键按下 → 弹出菜单(部分平台不会自动弹出 setContextMenu 设置的菜单)。
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case _keyShowWindow:
        showWindow();
        break;
      case _keyExit:
        quit();
        break;
    }
  }
}
