import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/exit_proxy_service.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// 桌面端系统托盘服务:封装托盘生命周期、窗口显隐与退出。
///
/// 仅在 Windows/macOS/Linux 桌面平台启用;移动端调用 [init] 会直接返回。
/// 单例:通过 [instance] 访问。
///
/// 基于 tray_manager 0.7+ 的 nativeapi 风格 API(TrayIcon/Menu/MenuItem)。
/// 原生句柄虽带 Finalizer(GC 兜底),但图标/菜单要在明确时机销毁(退出前
/// 毁图标避免残留),故持有全部引用、在 [_teardown] 统一显式释放。
class TrayService {
  TrayService._();
  static final TrayService _instance = TrayService._();
  static TrayService get instance => _instance;
  factory TrayService() => _instance;

  static const String _iconAsset = 'assets/desktop/logo.ico';

  bool _initialized = false;

  /// 托盘是否已成功初始化。未就绪时,关闭窗口应直接退出而非隐藏
  /// (否则窗口隐藏后无托盘图标可恢复,用户被锁在运行中的应用之外)。
  bool get isReady => _initialized;

  TrayIcon? _trayIcon;
  Image? _icon;
  Menu? _menu;
  MenuItem? _showWindowItem;
  MenuItem? _exitItem;
  ListenerId? _trayIconListenerId;

  /// 每个菜单项的点击监听,销毁时统一反注册并释放。
  final Map<MenuItem, ListenerId> _menuItemListeners = {};

  /// 初始化托盘(图标/tooltip/菜单)并注册事件监听。失败时降级,不抛异常。
  Future<void> init() async {
    if (_initialized) return;
    if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) return;

    try {
      final trayIcon = TrayIcon.create();
      if (trayIcon == null) {
        throw StateError('创建托盘图标失败');
      }
      _trayIcon = trayIcon;

      // 直接从 flutter_assets 目录加载,无需再释放到应用支持目录
      final icon = ImageAsset.fromAsset(_iconAsset);
      if (icon == null) {
        throw StateError('加载托盘图标失败: $_iconAsset');
      }
      _icon = icon;

      _trayIconListenerId = trayIcon.addListener(_onTrayIconEvent);
      trayIcon
        ..icon = icon
        ..setTooltip('Clash Sing') // localize() 会用当前语言覆盖
        ..setContextMenu(_buildMenu())
        ..setVisible(true);
      _initialized = true;
    } catch (error, stackTrace) {
      // 托盘初始化失败不应阻塞应用启动:降级为「点 X 直接退出」。
      _teardown();
      AppLogger.e('托盘初始化失败,降级不启用托盘', error: error, stackTrace: stackTrace);
    }
  }

  /// 用当前 locale 刷新 tooltip 与菜单文案。需在 MaterialApp 就绪后调用。
  ///
  /// label/tooltip 为热更新属性,直接赋值即改原生菜单,无需重建。
  Future<void> localize(S localizations) async {
    if (!_initialized) return;
    try {
      _trayIcon?.setTooltip(localizations.appTitle);
      _showWindowItem?.label = localizations.trayShowWindow;
      _exitItem?.label = localizations.trayExit;
    } catch (error, stackTrace) {
      AppLogger.w('刷新托盘文案失败', error: error, stackTrace: stackTrace);
    }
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
        _teardown();
      } catch (error, stackTrace) {
        AppLogger.w('销毁托盘失败', error: error, stackTrace: stackTrace);
      } finally {
        _initialized = false;
      }
    }
    await windowManager.destroy();
  }

  /// 构造托盘右键菜单,初始文案为英文兜底(localize 会随语言覆盖)。
  Menu _buildMenu() {
    final menu = Menu.create();
    if (menu == null) {
      throw StateError('创建托盘菜单失败');
    }
    _showWindowItem = _addItem(menu, 'Show Window', onClick: showWindow);
    menu.addSeparator();
    _exitItem = _addItem(menu, 'Exit', onClick: quit);
    _menu = menu;
    return menu;
  }

  /// 创建普通菜单项、挂点击监听并加入菜单,登记监听 id 以便统一释放。
  MenuItem _addItem(
    Menu menu,
    String label, {
    required Future<void> Function() onClick,
  }) {
    final item = MenuItem.createWithLabelAndType(label, MenuItemType.normal);
    if (item == null) {
      throw StateError('创建菜单项失败: $label');
    }
    final listenerId = item.addListener((event) {
      if (event is MenuItemClickedEvent) {
        unawaited(onClick());
      }
    });
    _menuItemListeners[item] = listenerId;
    menu.addItem(item);
    return item;
  }

  /// 托盘图标事件:左键单击恢复窗口;右键单击弹出菜单
  /// (部分平台不会自动弹出 setContextMenu 设置的菜单)。
  void _onTrayIconEvent(TrayIconEvent event) {
    switch (event) {
      case TrayIconClickedEvent():
        unawaited(showWindow());
      case TrayIconRightClickedEvent():
        _trayIcon?.openContextMenu();
      case TrayIconDoubleClickedEvent():
        // 双击不处理(与 0.5.x 行为一致)
        break;
    }
  }

  /// 释放全部原生句柄:图标监听 → 菜单项监听与菜单 → 图标 → 托盘图标。
  void _teardown() {
    final trayIcon = _trayIcon;
    final trayListenerId = _trayIconListenerId;
    if (trayIcon != null && trayListenerId != null) {
      trayIcon.removeListener(trayListenerId);
    }
    _trayIconListenerId = null;

    for (final MapEntry(key: item, value: listenerId)
        in _menuItemListeners.entries) {
      item.removeListener(listenerId);
      item.dispose();
    }
    _menuItemListeners.clear();
    _showWindowItem = null;
    _exitItem = null;
    _menu?.dispose();
    _menu = null;

    _icon?.dispose();
    _icon = null;
    trayIcon?.dispose();
    _trayIcon = null;
  }
}
