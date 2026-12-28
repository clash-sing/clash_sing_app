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
    return super.performKeyEquivalent(with: event)
  }
}
