import 'dart:io' as io;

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
    DesktopCommand.settings => withPrimary('5'),
    DesktopCommand.addSubscription => withPrimary('N'),
    DesktopCommand.search => withPrimary('F'),
    DesktopCommand.openLogs => withPrimary('6'),
    // Mac 键盘上回车那颗键叫 Return
    DesktopCommand.togglePower => withPrimary(mac ? 'Return' : 'Enter'),
    DesktopCommand.testLatency => mac ? '⌘R' : 'F5',
  };
}

/// 用键盘打开右键菜单的写法（右键菜单那一层自己听这个键，见 ContextMenuRegion；不是 [DesktopCommand]）。
String contextMenuShortcutLabel({bool? macOS}) => (macOS ?? io.Platform.isMacOS) ? '⇧F10' : 'Shift+F10';

/// 在桌面主框架上听键盘命令。
///
/// 只在主框架是最上面的一页时响应：开着二级页面、对话框、底部面板时不抢键
/// （那时候 Ctrl+N 之类应该没有反应，而不是在后面偷偷换页）。
/// macOS 上菜单栏里也有的那几个（⌘N、⌘,）先到这里：主框架在最上面时由这里处理，菜单收不到；
/// 开着别的页时这里不响应，键才到菜单，由菜单的动作先收起那些页再打开。
class DesktopShortcuts extends StatefulWidget {
  const DesktopShortcuts({super.key, required this.onCommand, required this.child, this.macOS});

  final ValueChanged<DesktopCommand> onCommand;
  final Widget child;

  /// 测试里指定平台；不给就看实际平台。
  final bool? macOS;

  @override
  State<DesktopShortcuts> createState() => _DesktopShortcutsState();
}

class _DesktopShortcutsState extends State<DesktopShortcuts> {
  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  /// 键盘焦点是不是在一个输入框里。
  bool get _editing {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused != null && focused.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    final keyboard = HardwareKeyboard.instance;
    final mac = widget.macOS ?? io.Platform.isMacOS;
    final command = desktopCommandFor(
      event.logicalKey,
      primary: mac ? keyboard.isMetaPressed : keyboard.isControlPressed,
      shift: keyboard.isShiftPressed,
      alt: keyboard.isAltPressed,
      macOS: mac,
    );
    if (command == null) return false;
    // 正在输入框里打字时，Ctrl+Enter 不拿来连接、断开：这个组合在输入框里常被当作「提交」，
    // 按下去把连接断了是意外
    if (command == DesktopCommand.togglePower && _editing) return false;
    widget.onCommand(command);
    return true;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
