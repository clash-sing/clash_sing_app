import 'dart:async';
import 'dart:io' as io;

import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面主框架里的键盘命令。
enum DesktopCommand {
  home,
  proxies,
  subscriptions,
  rules,
  settings,
  addSubscription,
  search,
  testLatency,
  togglePower,
  openLogs;

  /// 换到第几页；不是换页的命令返回 null。
  int? get branch => index <= DesktopCommand.settings.index ? index : null;
}

/// 这一下按键是哪个命令；不是快捷键返回 null。
///
/// [primary] 是平台的主修饰键按着没有（Windows、Linux 是 Ctrl，macOS 是 Command）。
/// 带 Shift、Alt 的组合不认：留给系统和输入法。
/// [macOS]：多认一个 ⌘R。Mac 键盘上 F5 默认是系统的功能键，要先按住 fn。
DesktopCommand? desktopCommandFor(
  LogicalKeyboardKey key, {
  required bool primary,
  bool shift = false,
  bool alt = false,
  bool macOS = false,
}) {
  if (shift || alt) return null;
  if (!primary) return key == LogicalKeyboardKey.f5 ? DesktopCommand.testLatency : null;
  return switch (key) {
    LogicalKeyboardKey.digit1 || LogicalKeyboardKey.numpad1 => DesktopCommand.home,
    LogicalKeyboardKey.digit2 || LogicalKeyboardKey.numpad2 => DesktopCommand.proxies,
    LogicalKeyboardKey.digit3 || LogicalKeyboardKey.numpad3 => DesktopCommand.subscriptions,
    LogicalKeyboardKey.digit4 || LogicalKeyboardKey.numpad4 => DesktopCommand.rules,
    LogicalKeyboardKey.digit5 || LogicalKeyboardKey.numpad5 || LogicalKeyboardKey.comma => DesktopCommand.settings,
    LogicalKeyboardKey.keyN => DesktopCommand.addSubscription,
    LogicalKeyboardKey.keyF => DesktopCommand.search,
    // 日志是侧栏的第六项，也认 6
    LogicalKeyboardKey.keyL || LogicalKeyboardKey.digit6 || LogicalKeyboardKey.numpad6 => DesktopCommand.openLogs,
    LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter => DesktopCommand.togglePower,
    LogicalKeyboardKey.keyR when macOS => DesktopCommand.testLatency,
    _ => null,
  };
}

/// 快捷键的写法，给设置页的列表用：「Ctrl+1」「⌘1」「F5」。
String desktopShortcutLabel(DesktopCommand command, {bool? macOS}) {
  final mac = macOS ?? io.Platform.isMacOS;
  String withPrimary(String key) => mac ? '⌘$key' : 'Ctrl+$key';
  return switch (command) {
    DesktopCommand.home => withPrimary('1'),
    DesktopCommand.proxies => withPrimary('2'),
    DesktopCommand.subscriptions => withPrimary('3'),
    DesktopCommand.rules => withPrimary('4'),
    // Mac 上每个应用的设置都是 ⌘,
    DesktopCommand.settings => withPrimary(mac ? ',' : '5'),
    DesktopCommand.addSubscription => withPrimary('N'),
    DesktopCommand.search => withPrimary('F'),
    DesktopCommand.openLogs => withPrimary('6'),
    // 不用菜单栏里的 ↩：emoji 字体里有它，会画成彩色的图
    DesktopCommand.togglePower => withPrimary(mac ? '⏎' : 'Enter'),
    DesktopCommand.testLatency => mac ? '⌘R' : 'F5',
  };
}

/// 用键盘打开右键菜单的写法（右键菜单那一层自己听这个键，见 ContextMenuRegion；不是 [DesktopCommand]）。
String contextMenuShortcutLabel({bool? macOS}) => (macOS ?? io.Platform.isMacOS) ? '⇧F10' : 'Shift+F10';

/// 返回上一页的写法。Mac 上 ⌘. 和 Esc 一样（见 macos/Runner/CancelKey.swift）。
String backShortcutLabel({bool? macOS}) => (macOS ?? io.Platform.isMacOS) ? 'Esc / ⌘.' : 'Esc';

/// Mac 菜单栏里点的命令，由主框架（[DesktopShortcuts]）执行。
final desktopMenuCommands = StreamController<DesktopCommand>.broadcast(sync: true);

/// 在桌面主框架上听键盘命令，以及 Mac 菜单栏里点的命令。
///
/// 只在主框架是最上面的一页时响应：开着二级页面、对话框、底部面板时不抢键
/// （那时候 Ctrl+N 之类应该没有反应，而不是在后面偷偷换页）。
/// macOS 上菜单栏里也有这些键，先到这里：主框架在最上面时由这里处理，菜单收不到。
/// 开着别的页时这里不响应，键才到菜单：⌘N、⌘, 先收起那些页再打开，别的命令那时候是灰的。
class DesktopShortcuts extends StatefulWidget {
  const DesktopShortcuts({
    super.key,
    required this.onCommand,
    required this.child,
    this.unavailable = const {},
    this.macOS,
  });

  final ValueChanged<DesktopCommand> onCommand;
  final Widget child;

  /// 现在做不了的命令：按了不响应，Mac 菜单栏里是灰的。
  final Set<DesktopCommand> unavailable;

  /// 测试里指定平台；不给就看实际平台。
  final bool? macOS;

  @override
  State<DesktopShortcuts> createState() => _DesktopShortcutsState();
}

class _DesktopShortcutsState extends State<DesktopShortcuts> {
  late final StreamSubscription<DesktopCommand> _menu;

  bool get _mac => widget.macOS ?? io.Platform.isMacOS;

  /// 主框架是最上面的一页。
  bool get _onTop => ModalRoute.of(context)?.isCurrent == true;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _menu = desktopMenuCommands.stream.listen((command) async {
      // 窗口藏着的时候不出帧，连接状态变了界面也没跟上：等重建完再执行，不按旧的状态做
      await WidgetsBinding.instance.endOfFrame;
      if (mounted && _onTop && !widget.unavailable.contains(command)) widget.onCommand(command);
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    unawaited(_menu.cancel());
    super.dispose();
  }

  // 上面盖了别的页、又关掉时也会走到这里（见 [_onTop]）
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncMenu();
  }

  @override
  void didUpdateWidget(DesktopShortcuts oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncMenu();
  }

  /// Mac 菜单栏里哪些命令能点。
  void _syncMenu() {
    if (!_mac) return;
    unawaited(
      MacDesktopChannel.instance.setMenuCommands([
        if (_onTop)
          for (final command in DesktopCommand.values)
            if (!widget.unavailable.contains(command)) command.name,
      ]),
    );
  }

  /// 键盘焦点是不是在一个输入框里。
  bool get _editing {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused != null && focused.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    if (!_onTop) return false;
    final keyboard = HardwareKeyboard.instance;
    final mac = _mac;
    // ⌃⌘F 这类组合是系统的（进入全屏幕），留给菜单栏
    if (mac && keyboard.isControlPressed) return false;
    final command = desktopCommandFor(
      event.logicalKey,
      primary: mac ? keyboard.isMetaPressed : keyboard.isControlPressed,
      shift: keyboard.isShiftPressed,
      alt: keyboard.isAltPressed,
      macOS: mac,
    );
    if (command == null || widget.unavailable.contains(command)) return false;
    // 正在输入框里打字时，Ctrl+Enter 不拿来连接、断开：这个组合在输入框里常被当作「提交」，
    // 按下去把连接断了是意外
    if (command == DesktopCommand.togglePower && _editing) return false;
    widget.onCommand(command);
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
