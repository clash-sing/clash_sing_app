import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var mainWindowCloseObserver: NSObjectProtocol?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    super.applicationDidFinishLaunching(notification)
    installMainWindowCloseObserver()
  }

  override func applicationWillTerminate(_ notification: Notification) {
    removeMainWindowCloseObserver()
    super.applicationWillTerminate(notification)
  }

  deinit {
    removeMainWindowCloseObserver()
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationShouldHandleReopen(
    _ sender: NSApplication,
    hasVisibleWindows flag: Bool
  ) -> Bool {
    if !flag, let window = mainFlutterWindow {
      if window.isMiniaturized {
        window.deminiaturize(self)
      }
      window.makeKeyAndOrderFront(self)
      NSApp.activate(ignoringOtherApps: true)
    }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  private func installMainWindowCloseObserver() {
    guard mainWindowCloseObserver == nil, let window = mainFlutterWindow else {
      return
    }
    mainWindowCloseObserver = NotificationCenter.default.addObserver(
      forName: NSWindow.willCloseNotification,
      object: window,
      queue: .main
    ) { _ in
      NSApp.terminate(nil)
    }
  }

  private func removeMainWindowCloseObserver() {
    if let observer = mainWindowCloseObserver {
      NotificationCenter.default.removeObserver(observer)
      mainWindowCloseObserver = nil
    }
  }
}
