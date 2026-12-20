import Foundation
import Libbox
import NetworkExtension

/// macOS PacketTunnel 扩展主入口：
/// 负责初始化 App Group 共享目录、轮转 `box.log`、启动 `LibboxCommandServer` 与 sing-box 内核，
/// 并响应宿主进程的热重载消息与系统休眠/唤醒事件。
final class PacketTunnelProvider: NEPacketTunnelProvider {
  private let stateLock = NSLock()
  private var commandServer: LibboxCommandServer?
  private var platformInterface: PacketTunnelPlatformInterface?
  private var sharedDirectoryURL: URL?

  override func startTunnel(options: [String: NSObject]?) async throws {
    let sharedDir = AppBundleConfig.resolveSharedDirectoryURL()
    sharedDirectoryURL = sharedDir

    let workingDir = AppBundleConfig.workingDirectoryURL(base: sharedDir)
    let tempDir = AppBundleConfig.tempDirectoryURL(base: sharedDir)
    _ = AppBundleConfig.ensureWritableDirectory(workingDir)
    _ = AppBundleConfig.ensureWritableDirectory(tempDir)
    TunnelFileLogger.rotateIfNeeded(baseDir: sharedDir)
    TunnelFileLogger.clearLastError(baseDir: sharedDir)
    TunnelFileLogger.appendExtensionLog("INFO", "开始启动 PacketTunnel，sharedDir=\(sharedDir.path)", baseDir: sharedDir)

    do {
      let patchedConfig = try loadPatchedConfig(baseDir: sharedDir)

      let setupOptions = LibboxSetupOptions()
      setupOptions.basePath = sharedDir.path
      setupOptions.workingPath = workingDir.path
      setupOptions.tempPath = tempDir.path
      setupOptions.logMaxLines = 3000
      setupOptions.oomKillerEnabled = false
      #if DEBUG
      setupOptions.debug = true
      #else
      setupOptions.debug = false
      #endif

      var setupError: NSError?
      LibboxSetup(setupOptions, &setupError)
      if let setupError {
        throw setupError
      }

      let interface = PacketTunnelPlatformInterface(tunnel: self, baseDir: sharedDir)
      var serverError: NSError?
      guard let server = LibboxNewCommandServer(interface, interface, &serverError) else {
        throw serverError ?? makeError("创建 LibboxCommandServer 失败")
      }
      if let serverError {
        throw serverError
      }

      try server.start()

      withLock {
        self.platformInterface = interface
        self.commandServer = server
      }

      let overrideOptions = LibboxOverrideOptions()
      try server.startOrReloadService(patchedConfig, options: overrideOptions)
      TunnelFileLogger.appendExtensionLog("INFO", "sing-box 内核启动成功", baseDir: sharedDir)
    } catch {
      let message = error.localizedDescription
      TunnelFileLogger.appendExtensionLog("ERROR", "启动失败：\(message)", baseDir: sharedDir)
      TunnelFileLogger.writeLastError(code: "START_FAILED", message: message, baseDir: sharedDir)
      teardownKernel()
      throw error
    }
  }

  override func stopTunnel(with reason: NEProviderStopReason) async {
    let sharedDir = sharedDirectoryURL ?? AppBundleConfig.resolveSharedDirectoryURL()
    TunnelFileLogger.appendExtensionLog("INFO", "停止 PacketTunnel，reason=\(reason.rawValue)", baseDir: sharedDir)
    teardownKernel()
  }

  override func handleAppMessage(_ messageData: Data) async -> Data? {
    let command = String(data: messageData, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if command == "reload" {
      do {
        try await reloadService()
        return "OK".data(using: .utf8)
      } catch {
        return "ERR:\(error.localizedDescription)".data(using: .utf8)
      }
    }
    return nil
  }

  override func sleep() async {
    withLock { commandServer }?.pause()
  }

  override func wake() {
    withLock { commandServer }?.wake()
  }

  /// 读取最新的 `<AppGroup>/using_config.json` 并原地热重载 sing-box 服务。
  func reloadService() async throws {
    let sharedDir = sharedDirectoryURL ?? AppBundleConfig.resolveSharedDirectoryURL()
    TunnelFileLogger.rotateIfNeeded(baseDir: sharedDir)
    guard let server = withLock({ commandServer }) else {
      throw makeError("CommandServer 未运行，无法重载配置")
    }
    do {
      let patchedConfig = try loadPatchedConfig(baseDir: sharedDir)
      let overrideOptions = LibboxOverrideOptions()
      try server.startOrReloadService(patchedConfig, options: overrideOptions)
      TunnelFileLogger.appendExtensionLog("INFO", "sing-box 配置热重载成功", baseDir: sharedDir)
    } catch {
      let message = error.localizedDescription
      TunnelFileLogger.appendExtensionLog("ERROR", "配置热重载失败：\(message)", baseDir: sharedDir)
      TunnelFileLogger.writeLastError(code: "RELOAD_FAILED", message: message, baseDir: sharedDir)
      throw error
    }
  }

  /// 内核主动请求停止隧道时由 `LibboxCommandServerHandler.serviceStop()` 触发。
  func stopServiceFromKernel() {
    teardownKernel()
    cancelTunnelWithError(nil)
  }

  private func loadPatchedConfig(baseDir: URL) throws -> String {
    let configURL = AppBundleConfig.activeConfigFileURL(base: baseDir)
    guard FileManager.default.fileExists(atPath: configURL.path) else {
      throw makeError("未找到生效配置文件：\(configURL.path)")
    }
    let rawConfig = try String(contentsOf: configURL, encoding: .utf8)
    guard !rawConfig.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw makeError("生效配置文件内容为空")
    }
    let logURL = AppBundleConfig.boxLogFileURL(base: baseDir)
    return try TunnelFileLogger.injectLogOutput(into: rawConfig, logFileURL: logURL)
  }

  private func teardownKernel() {
    let (server, interface) = withLock { () -> (LibboxCommandServer?, PacketTunnelPlatformInterface?) in
      let s = commandServer
      let i = platformInterface
      commandServer = nil
      platformInterface = nil
      return (s, i)
    }
    try? server?.closeService()
    server?.close()
    interface?.reset()
  }

  private func withLock<T>(_ block: () -> T) -> T {
    stateLock.lock()
    defer { stateLock.unlock() }
    return block()
  }

  private func makeError(_ message: String) -> NSError {
    NSError(
      domain: "PacketTunnel",
      code: -1,
      userInfo: [NSLocalizedDescriptionKey: message]
    )
  }
}
