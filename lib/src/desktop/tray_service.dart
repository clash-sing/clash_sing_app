import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:clash_sing_app/src/desktop/exit_proxy_service.dart';
import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
import 'package:clash_sing_app/src/desktop/tray_menu_model.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:tray_manager/tray_manager.dart';
import 'package:win32/win32.dart' show GetSystemMetrics, SM_CXSMICON;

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

  /// 测试用的隔离实例：当作已经初始化，没有原生图标和菜单。
  @visibleForTesting
  factory TrayService.forTest() => TrayService._().._initialized = true;

  static const String _linuxIconAsset = 'assets/desktop/logo.ico';
  static const String _macosIconAsset = 'assets/desktop/tray_icon_macos.png';

  /// Windows 托盘图标：[size] 是系统要的边长（像素）。
  ///
  /// 16、20、24、32 对应 100%、125%、150%、200% 缩放，是按那个大小单独画的，取同样大小的一张就不会被
  /// 缩放。没有同样大小的取大一号的，由托盘库缩小。
  @visibleForTesting
  static String windowsIconFor({required bool connected, required int size}) {
    const sizes = [16, 20, 24, 32, 64];
    final file = sizes.firstWhere((s) => s >= size, orElse: () => sizes.last);
    return 'assets/desktop/tray/cat-${connected ? 'connected' : 'disconnected'}-$file.png';
  }

  /// Windows：托盘库会不会按任务栏的深浅正确上色。它读系统的「浅色任务栏」设置，读不到就当成浅色、
  /// 涂成黑色；这个设置从 18362 版才有，更早的系统任务栏只有深色。[osVersion] 是
  /// [Platform.operatingSystemVersion]。
  @visibleForTesting
  static bool windowsTintsIcon(String osVersion) {
    final build = int.tryParse(RegExp(r'Build (\d+)').firstMatch(osVersion)?.group(1) ?? '');
    return build == null || build >= 18362;
  }

  /// 按平台返回托盘图标资产路径：macOS 使用 18×18pt (@2x) 单色 Template PNG，Linux 使用多尺寸 ICO。
  /// Windows 见 [windowsIconFor]。
  @visibleForTesting
  static String iconAssetFor({required bool isMacOS}) =>
      isMacOS ? _macosIconAsset : _linuxIconAsset;

  bool _initialized = false;
  bool _quitting = false;
  Future<void>? _quitFuture;

  /// 是否已进入退出流程（避免 ⌘Q / Dock Quit 与托盘退出重复触发停代理）。
  bool get isQuitting => _quitting;

  /// 托盘是否已成功初始化。未就绪时,关闭窗口应直接退出而非隐藏
  /// (否则窗口隐藏后无托盘图标可恢复,用户被锁在运行中的应用之外)。
  bool get isReady => _initialized;

  TrayIcon? _trayIcon;
  Image? _icon;

  /// 现在的图标是不是已连接的那一张。
  bool _iconConnected = false;
  Menu? _menu;
  MenuItem? _showWindowItem;
  MenuItem? _exitItem;
  ListenerId? _trayIconListenerId;

  /// 菜单里随连接状态变的那几项现在是什么样（见 [sync]）；null 是还没给过。
  TrayMenuModel? _model;

  /// 已经成功装进托盘的那一份。
  TrayMenuModel? _synced;

  @visibleForTesting
  TrayMenuModel? get syncedModel => _synced;

  Future<void> Function(TrayPowerAction action)? _onPower;
  Future<void> Function(String mode)? _onMode;
  Future<void> Function()? _onNode;

  /// 菜单正开着（听得到的平台见 [tracksMenuOpen]）。
  bool _menuOpen = false;
  String _showWindowLabel = 'Show Window';
  String _exitLabel = 'Exit';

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
      final iconAsset = _iconAsset(connected: false);
      final icon = ImageAsset.fromAsset(iconAsset);
      if (icon == null) {
        throw StateError('加载托盘图标失败: $iconAsset');
      }
      _icon = icon;

      _trayIconListenerId = trayIcon.addListener(_onTrayIconEvent);
      trayIcon.icon = icon;
      // 单色图标由系统或托盘库按菜单栏、任务栏的深浅上色
      if (Platform.isMacOS || (Platform.isWindows && windowsTintsIcon(Platform.operatingSystemVersion))) {
        trayIcon.isIconTemplate = true;
      }
      trayIcon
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

  static String _iconAsset({required bool connected}) => Platform.isWindows
      ? windowsIconFor(connected: connected, size: GetSystemMetrics(SM_CXSMICON))
      : iconAssetFor(isMacOS: Platform.isMacOS);

  /// Windows：换成 [connected] 的那张图标。别的平台只有一张。
  void _setConnectedIcon(bool connected) {
    final trayIcon = _trayIcon;
    if (trayIcon == null || !Platform.isWindows || connected == _iconConnected) return;
    final icon = ImageAsset.fromAsset(_iconAsset(connected: connected));
    if (icon == null) return;
    trayIcon.icon = icon;
    _icon?.dispose();
    _icon = icon;
    _iconConnected = connected;
  }

  /// 用当前 locale 刷新 tooltip 与菜单文案。需在 MaterialApp 就绪后调用。
  ///
  /// label/tooltip 为热更新属性,直接赋值即改原生菜单,无需重建。
  Future<void> localize(S localizations) async {
    if (!_initialized) return;
    try {
      // 有状态以后提示文字由 sync 给（带着连没连上）；这里只在还没有状态时写应用名
      if (_model == null) _trayIcon?.setTooltip(localizations.appTitle);
      _showWindowLabel = localizations.trayShowWindow;
      _exitLabel = localizations.trayExit;
      _showWindowItem?.label = _showWindowLabel;
      _exitItem?.label = _exitLabel;
    } catch (error, stackTrace) {
      AppLogger.w('刷新托盘文案失败', error: error, stackTrace: stackTrace);
    }
  }

  /// 把菜单里的「连接 / 断开」、换节点和出站模式换成 [model] 的样子。
  ///
  /// 窗口收进托盘以后，这几件最常做的事不用先把窗口叫出来。内容没变时只重试上次没换成的图标；
  /// 变了就整份菜单重建（项数会变：出站模式只在连着时有），只有提示文字或图标变时不动菜单。
  /// 失败只记日志，不影响应用。
  void sync(
    TrayMenuModel model, {
    required Future<void> Function(TrayPowerAction action) onPower,
    required Future<void> Function(String mode) onMode,
    required Future<void> Function() onNode,
  }) {
    _onPower = onPower;
    _onMode = onMode;
    _onNode = onNode;
    if (!_initialized) return;
    // 和已经装上的一样也要记下：菜单开着时变了又变回来，关上以后不能装中途那一份
    _model = model;
    _applyModel();
  }

  void _applyModel() {
    final model = _model;
    if (!_initialized || model == null) return;
    try {
      // 图标不等菜单关：菜单开着时连上或断开，图标马上换。也在「内容没变就返回」之前：图标没加载
      // 成功时不抛异常，下面照常记下这一份，下一次同样的状态要能走到这里再试。图标已经是对的时它什么都不做
      _setConnectedIcon(model.connected);
      // 菜单开着时不能换掉它：macOS 上窗口库收不到「菜单关了」，图标从此只弹旧菜单；Windows 上
      // 菜单还画着，但点哪一项都没有反应。等它关了，提示文字和菜单一起换
      if (_menuOpen) return;
      if (model == _synced) return;
      _trayIcon?.setTooltip(model.tooltip);
      final synced = _synced;
      if (synced == null || !model.sameMenu(synced)) {
        _disposeMenu();
        _trayIcon?.setContextMenu(_buildMenu());
      }
      // 成功了才记下：失败的话下一次同样的状态还会再试
      _synced = model;
    } catch (error, stackTrace) {
      _synced = null;
      AppLogger.w('刷新托盘菜单失败', error: error, stackTrace: stackTrace);
    }
  }

  /// 隐藏窗口到系统托盘(应用不退出)。
  Future<void> hideWindow() async {
    DesktopWindow.instance.hide();
  }

  /// 恢复并聚焦窗口。失败只记日志：调它的地方（从托盘发起连接）不该因为窗口没叫出来就中断。
  Future<void> showWindow() async {
    try {
      DesktopWindow.instance.show();
      DesktopWindow.instance.focus();
    } catch (error, stackTrace) {
      AppLogger.w('恢复窗口失败', error: error, stackTrace: stackTrace);
    }
  }

  /// 执行退出前清理（按代理状态与设置停代理 + 销毁托盘图标），并发调用共享同一 Future 保证幂等。
  Future<void> prepareQuit() {
    final existing = _quitFuture;
    if (existing != null) return existing;
    _quitting = true;
    final future = _runPrepareQuit();
    _quitFuture = future;
    return future;
  }

  Future<void> _runPrepareQuit() async {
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
  }

  /// 真正退出:先按代理状态与设置停止代理(默认停止,见 ExitProxyService),
  /// 再销毁托盘(避免图标残留),最后退出进程。
  Future<void> quit() async {
    await prepareQuit();
    if (Platform.isMacOS) {
      final terminated = await MacDesktopChannel.instance.terminateNow();
      if (terminated) return;
    }
    DesktopWindow.instance.destroy();
  }

  /// 要不要听菜单的打开和关上：这两个平台要等菜单关了再换（见 [_applyModel]）。
  @visibleForTesting
  static bool tracksMenuOpen({required bool isWindows, required bool isMacOS}) => isWindows || isMacOS;

  /// 构造托盘右键菜单：上次没连上（见 [TrayMenuModel.failed]）、连接 / 断开、
  /// 换节点（连着时，见 [TrayMenuModel.nodeLabel]）、出站模式（连着时）、显示窗口、退出。
  /// 固定两项的初始文案为英文兜底(localize 会随语言覆盖)。
  Menu _buildMenu() {
    final menu = Menu.create();
    if (menu == null) {
      throw StateError('创建托盘菜单失败');
    }
    if (tracksMenuOpen(isWindows: Platform.isWindows, isMacOS: Platform.isMacOS)) menu.addListener(_onMenuEvent);
    final model = _model;
    if (model != null) {
      final failed = model.failed;
      if (failed != null) _addItem(menu, failed, enabled: false, onClick: () async {});
      _addItem(
        menu,
        model.powerLabel,
        enabled: model.powerEnabled,
        onClick: () async => _onPower?.call(model.powerAction),
      );
      final nodeLabel = model.nodeLabel;
      if (nodeLabel != null) {
        menu.addSeparator();
        final currentNode = model.currentNode;
        if (currentNode != null) _addItem(menu, currentNode, enabled: false, onClick: () async {});
        _addItem(menu, nodeLabel, onClick: () async => _onNode?.call());
      }
      if (model.modes.isNotEmpty) {
        menu.addSeparator();
        for (final mode in model.modes) {
          _addItem(
            menu,
            mode.label,
            type: MenuItemType.radio,
            checked: mode.checked,
            onClick: () async => _onMode?.call(mode.mode),
          );
        }
      }
      menu.addSeparator();
    }
    _showWindowItem = _addItem(menu, _showWindowLabel, onClick: showWindow);
    menu.addSeparator();
    _exitItem = _addItem(menu, _exitLabel, onClick: quit);
    _menu = menu;
    return menu;
  }

  /// 创建菜单项、挂点击监听并加入菜单,登记监听 id 以便统一释放。
  MenuItem _addItem(
    Menu menu,
    String label, {
    required Future<void> Function() onClick,
    MenuItemType type = MenuItemType.normal,
    bool enabled = true,
    bool checked = false,
  }) {
    final item = MenuItem.createWithLabelAndType(label, type);
    if (item == null) {
      throw StateError('创建菜单项失败: $label');
    }
    if (!enabled) item.isEnabled = false;
    if (type == MenuItemType.radio) {
      item.state = checked ? MenuItemState.checked : MenuItemState.unchecked;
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

  @visibleForTesting
  void handleMenuEvent(MenuEvent event) => _onMenuEvent(event);

  @visibleForTesting
  Menu buildMenu() => _buildMenu();

  void _onMenuEvent(MenuEvent event) {
    switch (event) {
      case MenuOpenedEvent():
        _menuOpen = true;
      case MenuClosedEvent():
        _menuOpen = false;
        _applyModel();
      default:
        break;
    }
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

    _disposeMenu();

    _icon?.dispose();
    _icon = null;
    trayIcon?.dispose();
    _trayIcon = null;
  }

  /// 释放菜单项的监听、菜单项和菜单本身。
  void _disposeMenu() {
    for (final MapEntry(key: item, value: listenerId)
        in _menuItemListeners.entries) {
      item.removeListener(listenerId);
      item.dispose();
    }
    _menuItemListeners.clear();
    _showWindowItem = null;
    _exitItem = null;
    _menuOpen = false;
    _menu?.dispose();
    _menu = null;
  }
}
