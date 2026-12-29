import Cocoa
import FlutterMacOS
import ServiceManagement

@main
class AppDelegate: FlutterAppDelegate, NSMenuItemValidation {
  private static let desktopChannelName = "com.clashsing.desktop"

  private var mainWindowCloseObserver: NSObjectProtocol?
  private var scrollerStyleObserver: NSObjectProtocol?
  private lazy var menuTitles = NSApp.mainMenu.map(MainMenuTitles.init)
  /// 菜单里应用自己的命令，现在哪些能点（名字见 Dart 的 `DesktopCommand`）。
  private var menuCommands: Set<String> = []
  private var desktopChannel: FlutterMethodChannel?
  private var launchedAsLoginItem = false
  private var readyToTerminate = false
  private var terminatingInProgress = false
  private var terminateTimeoutWorkItem: DispatchWorkItem?

  override func applicationWillFinishLaunching(_ notification: Notification) {
    detectLoginItemLaunch()
    // 趁系统还没往菜单里加自己的项，先记下每一项的原文
    _ = menuTitles
    super.applicationWillFinishLaunching(notification)
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    detectLoginItemLaunch()
    super.applicationDidFinishLaunching(notification)
    if launchedAsLoginItem {
      mainFlutterWindow?.orderOut(nil)
    }
    installMainWindowCloseObserver()
    if let window = mainFlutterWindow,
       let controller = window.contentViewController as? FlutterViewController {
      configureDesktopChannel(
        messenger: controller.engine.binaryMessenger,
        window: window
      )
    }
  }

  override func applicationWillTerminate(_ notification: Notification) {
    terminateTimeoutWorkItem?.cancel()
    terminateTimeoutWorkItem = nil
    removeMainWindowCloseObserver()
    super.applicationWillTerminate(notification)
  }

  deinit {
    removeMainWindowCloseObserver()
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  /// 使用 AppKit 标准的 `.terminateLater` + `reply(toApplicationShouldTerminate: true)`
  /// 处理退出前停代理清理，避免 `FlutterAppDelegate` 首次返回 `.terminateCancel`
  /// 导致外部 AppleEvent `quit` 收到 `userCanceledErr (-128)` 或打断系统重启/关机。
  override func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
    if readyToTerminate {
      return .terminateNow
    }
    guard let channel = desktopChannel else {
      return .terminateNow
    }
    if terminatingInProgress {
      return .terminateLater
    }

    terminatingInProgress = true

    let finishTermination: () -> Void = { [weak self, weak sender] in
      guard let self, !self.readyToTerminate else { return }
      self.readyToTerminate = true
      self.terminateTimeoutWorkItem?.cancel()
      self.terminateTimeoutWorkItem = nil
      sender?.reply(toApplicationShouldTerminate: true)
    }

    let timeout = DispatchWorkItem(block: finishTermination)
    terminateTimeoutWorkItem = timeout
    DispatchQueue.main.asyncAfter(deadline: .now() + 4.0, execute: timeout)

    channel.invokeMethod("prepareForTerminate", arguments: nil) { _ in
      DispatchQueue.main.async(execute: finishTermination)
    }
    return .terminateLater
  }

  override func applicationShouldHandleReopen(
    _ sender: NSApplication,
    hasVisibleWindows flag: Bool
  ) -> Bool {
    if !flag {
      revealMainWindow()
    }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// 响应顶部菜单栏 `Settings… (⌘,)`：唤起主窗口并通知 Dart 层切至设置页。
  @IBAction func openSettings(_ sender: Any?) {
    revealMainWindow()
    desktopChannel?.invokeMethod("onOpenSettings", arguments: nil)
  }

  /// 响应顶部菜单栏「文件 → 添加订阅…」。
  @IBAction func addSubscription(_ sender: Any?) {
    revealMainWindow()
    desktopChannel?.invokeMethod("onAddSubscription", arguments: nil)
  }

  /// 菜单里应用自己的命令（换页、连接、搜索、测延迟）：叫什么写在菜单项的 identifier 里，由 Dart 层执行。
  @IBAction func runCommand(_ sender: NSMenuItem) {
    // 界面已经决定不响应的按键（例如在输入框里按 ⌘↩）：不从菜单再执行一次。
    // 窗口收起、最小化时按键不经过界面，直接到这里，照常执行
    if (mainFlutterWindow as? MainFlutterWindow)?.isReturningKey == true { return }
    // 一直按着时只算第一下。用鼠标点菜单时不是按键事件，读 isARepeat 会抛异常：先看类型
    if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
    guard let command = sender.identifier?.rawValue else { return }
    revealMainWindow()
    desktopChannel?.invokeMethod("onMenuCommand", arguments: command)
  }

  /// 「编辑」菜单里的一项，由 Dart 层作用在正在编辑的输入框上（见 ClashSingApplication）。
  func runEditCommand(_ command: String) {
    desktopChannel?.invokeMethod("onEditMenu", arguments: command)
  }

  func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
    guard menuItem.action == #selector(runCommand(_:)) else { return true }
    return menuItem.identifier.map { menuCommands.contains($0.rawValue) } ?? false
  }

  /// 响应顶部菜单栏「帮助 → Clash Sing 帮助」：用浏览器打开官网，窗口不动。
  @IBAction func openHelp(_ sender: Any?) {
    desktopChannel?.invokeMethod("onOpenHelp", arguments: nil)
  }

  private func revealMainWindow() {
    guard let window = mainFlutterWindow else { return }
    if window.isMiniaturized {
      window.deminiaturize(self)
    }
    window.makeKeyAndOrderFront(self)
    NSApp.activate(ignoringOtherApps: true)
  }

  private func detectLoginItemLaunch() {
    if launchedAsLoginItem { return }
    if ProcessInfo.processInfo.arguments.contains("--autostart") {
      launchedAsLoginItem = true
      return
    }
    guard let event = NSAppleEventManager.shared().currentAppleEvent,
          event.eventID == AEEventID(kAEOpenApplication),
          let propData = event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData)) else {
      return
    }
    if propData.enumCodeValue == DescType(keyAELaunchedAsLogInItem) {
      launchedAsLoginItem = true
    }
  }

  func configureDesktopChannel(messenger: FlutterBinaryMessenger, window: NSWindow) {
    if mainFlutterWindow == nil {
      mainFlutterWindow = window
    }
    guard desktopChannel == nil else {
      return
    }
    let channel = FlutterMethodChannel(
      name: Self.desktopChannelName,
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      self.handleDesktopMethodCall(call, result: result)
    }
    desktopChannel = channel
    // 「自动」时插拔鼠标也会变
    scrollerStyleObserver = NotificationCenter.default.addObserver(
      forName: NSScroller.preferredScrollerStyleDidChangeNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.desktopChannel?.invokeMethod(
        "onScrollbarsAlwaysShown",
        arguments: NSScroller.preferredScrollerStyle == .legacy
      )
    }
  }

  private func handleDesktopMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getStartupInfo":
      let windowAddr = mainFlutterWindow.map {
        Int(bitPattern: Unmanaged.passUnretained($0).toOpaque())
      } ?? 0
      result([
        "autoStartEnabled": SMAppService.mainApp.status == .enabled,
        "launchedAsLoginItem": launchedAsLoginItem,
        "mainWindowAddress": windowAddr,
      ])
    case "showWindow":
      revealMainWindow()
      result(nil)
    case "getReduceMotion":
      result(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
    case "getScrollbarsAlwaysShown":
      result(NSScroller.preferredScrollerStyle == .legacy)
    case "setWindowDark":
      mainFlutterWindow?.appearance = NSAppearance(named: call.arguments as? Bool == true ? .darkAqua : .aqua)
      result(nil)
    case "setMenuTitles":
      if let titles = call.arguments as? [String: String] {
        menuTitles?.apply(titles)
      }
      result(nil)
    case "setMenuCommands":
      menuCommands = Set(call.arguments as? [String] ?? [])
      result(nil)
    case "getAutoStartEnabled":
      result(SMAppService.mainApp.status == .enabled)
    case "setAutoStartEnabled":
      let enabled: Bool
      if let dict = call.arguments as? [String: Any], let flag = dict["enabled"] as? Bool {
        enabled = flag
      } else if let flag = call.arguments as? Bool {
        enabled = flag
      } else {
        enabled = false
      }
      do {
        if enabled {
          if SMAppService.mainApp.status != .enabled {
            try SMAppService.mainApp.register()
          }
        } else {
          if SMAppService.mainApp.status != .notRegistered {
            try SMAppService.mainApp.unregister()
          }
        }
        result(SMAppService.mainApp.status == .enabled)
      } catch {
        result(FlutterError(
          code: "AUTO_START_FAILED",
          message: error.localizedDescription,
          details: nil
        ))
      }
    case "terminateNow":
      readyToTerminate = true
      terminateTimeoutWorkItem?.cancel()
      terminateTimeoutWorkItem = nil
      result(nil)
      DispatchQueue.main.async {
        NSApp.terminate(nil)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func installMainWindowCloseObserver() {
    guard mainWindowCloseObserver == nil, let window = mainFlutterWindow else {
      return
    }
    mainWindowCloseObserver = NotificationCenter.default.addObserver(
      forName: NSWindow.willCloseNotification,
      object: window,
      queue: .main
    ) { [weak self] _ in
      guard let self, !self.terminatingInProgress, !self.readyToTerminate else { return }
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
