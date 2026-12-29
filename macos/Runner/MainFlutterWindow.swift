import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    (NSApp.delegate as? AppDelegate)?.configureDesktopChannel(
      messenger: flutterViewController.engine.binaryMessenger,
      window: self
    )
    // 窗口启动时不显示（MainMenu.xib 里的 visibleAtLaunch）：Dart 先设好位置和大小再显示。已经显示的窗口再改大小，
    // 退出全屏时系统会还原成第一次显示时的大小。引擎平常等窗口显示才启动，所以在这里启动
    flutterViewController.engine.run(withEntrypoint: nil)

    super.awakeFromNib()
  }

  /// 界面上正在编辑输入框：键盘交给了 Flutter 收字用的那个文本视图。
  var isEditingText: Bool { firstResponder is NSTextView }

  /// 「撤销」「重做」由窗口回答能不能点：撤销记录在 Dart 那边，系统这边一直是空的。
  override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    switch menuItem.action {
    case Selector(("undo:")), Selector(("redo:")): return isEditingText
    default: return super.validateMenuItem(menuItem)
    }
  }

  /// 界面不响应的按键，Flutter 会交回窗口，窗口再拿去问菜单。在这中间是 true。
  private(set) var isReturningKey = false

  override func keyDown(with event: NSEvent) {
    isReturningKey = true
    defer { isReturningKey = false }
    super.keyDown(with: event)
  }

  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    if let escape = event.escapeForCommandPeriod {
      escape.forEach(sendEvent)
      return true
    }
    // ⌘↩ 一直按着时只算第一下。窗口收起时第一下由菜单执行，窗口出来以后界面没见过这颗键按下，
    // 会把重复的当成新按的一下，把刚连上的又断开
    if event.type == .keyDown, event.isARepeat, event.charactersIgnoringModifiers == "\r",
       event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command {
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
}

/// 应用对象（Info.plist 的 NSPrincipalClass）：只为拦下「编辑」菜单里的几项。
///
/// 系统把「剪切」「粘贴」「删除」发给 Flutter 收字用的那个文本视图，改动不会回到界面上的输入框，看起来像
/// 没有反应。所以主窗口里正在编辑时转给 Dart 执行（见 mac_edit_menu.dart）。键盘在文件选择框、关于窗口里时
/// 照系统原来的动作走。「拷贝」只读，系统自己的就行。
@objc(ClashSingApplication)
final class ClashSingApplication: NSApplication {
  private static let editCommands = [
    "undo:": "undo", "redo:": "redo", "cut:": "cut", "paste:": "paste", "pasteAsPlainText:": "paste",
    "delete:": "delete", "selectAll:": "selectAll",
  ]

  override func sendAction(_ action: Selector, to target: Any?, from sender: Any?) -> Bool {
    guard sender is NSMenuItem,
          let command = Self.editCommands[NSStringFromSelector(action)],
          let window = keyWindow as? MainFlutterWindow, window.isEditingText else {
      return super.sendAction(action, to: target, from: sender)
    }
    // 界面已经决定不响应的按键：不从菜单再执行一次
    if !window.isReturningKey {
      (delegate as? AppDelegate)?.runEditCommand(command)
    }
    return true
  }
}
