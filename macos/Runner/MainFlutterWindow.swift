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

    super.awakeFromNib()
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
