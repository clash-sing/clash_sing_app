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
  private var activePorts: EffectivePorts?
  private var stopRequested = false

  /// 当前是否已收到停止/取消请求（包含宿主 `"abort"` 消息、`stopTunnel` 或任务取消）。
  var isStopRequested: Bool {
    withLock { stopRequested } || Task.isCancelled
  }

  override func startTunnel(options: [String: NSObject]?) async throws {
    withLock { stopRequested = false }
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
      if isStopRequested {
        throw makeError("连接已取消")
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
      if isStopRequested {
        throw makeError("连接已取消")
      }

      let effective = try startOrReloadWithPortFallback(
        server: server,
        baseDir: sharedDir,
        activePorts: nil
      )
      TunnelFileLogger.appendExtensionLog(
        "INFO",
        "sing-box 内核启动成功（mixed=\(effective.mixed.map(String.init) ?? "-"), clashApi=\(effective.clashApi.map(String.init) ?? "-")）",
        baseDir: sharedDir
      )
    } catch {
      let message = error.localizedDescription
      if isStopRequested {
        TunnelFileLogger.appendExtensionLog("INFO", "启动已取消：\(message)", baseDir: sharedDir)
      } else {
        TunnelFileLogger.appendExtensionLog("ERROR", "启动失败：\(message)", baseDir: sharedDir)
        TunnelFileLogger.writeLastError(code: "START_FAILED", message: message, baseDir: sharedDir)
      }
      TunnelPortResolver.clearEffectivePorts(baseDir: sharedDir)
      teardownKernel()
      throw error
    }
  }

  override func stopTunnel(with reason: NEProviderStopReason) async {
    withLock { stopRequested = true }
    withLock { platformInterface }?.abortPendingStartup()
    let sharedDir = sharedDirectoryURL ?? AppBundleConfig.resolveSharedDirectoryURL()
    TunnelFileLogger.appendExtensionLog("INFO", "停止 PacketTunnel，reason=\(reason.rawValue)", baseDir: sharedDir)
    teardownKernel()
  }

  override func handleAppMessage(_ messageData: Data) async -> Data? {
    let command = String(data: messageData, encoding: .utf8)?
      .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    if command == "abort" {
      withLock { stopRequested = true }
      withLock { platformInterface }?.abortPendingStartup()
      teardownKernel()
      return "OK".data(using: .utf8)
    }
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
      let currentActive = withLock { activePorts }
      let effective = try startOrReloadWithPortFallback(
        server: server,
        baseDir: sharedDir,
        activePorts: currentActive
      )
      TunnelFileLogger.appendExtensionLog(
        "INFO",
        "sing-box 配置热重载成功（mixed=\(effective.mixed.map(String.init) ?? "-"), clashApi=\(effective.clashApi.map(String.init) ?? "-")）",
        baseDir: sharedDir
      )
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

  private func startOrReloadWithPortFallback(
    server: LibboxCommandServer,
    baseDir: URL,
    activePorts: EffectivePorts?
  ) throws -> EffectivePorts {
    let rawConfig = try loadRawConfig(baseDir: baseDir)
    let logURL = AppBundleConfig.boxLogFileURL(base: baseDir)
    let lastEffective = TunnelPortResolver.readEffectivePorts(baseDir: baseDir)
    var excludedPorts = Set<Int>()
    let maxAttempts = 3

    for attempt in 1...maxAttempts {
      if isStopRequested {
        throw makeError("连接已取消")
      }
      let resolved = try TunnelPortResolver.resolveAndPatch(
        configContent: rawConfig,
        logFileURL: logURL,
        lastEffective: lastEffective,
        activePorts: activePorts,
        excludedPorts: excludedPorts
      )
      // 启动/热重载前先做毫秒级配置校验，遇到越界端口或非法字段立即抛精确错误，
      // 避免进入 Go 启动期异常退出导致耗时数秒后回退到系统模糊兜底文案。
      var checkError: NSError?
      if !LibboxCheckConfig(resolved.patchedConfig, &checkError) {
        throw checkError ?? makeError("sing-box 配置校验失败")
      }
      if isStopRequested {
        throw makeError("连接已取消")
      }
      do {
        let overrideOptions = LibboxOverrideOptions()
        try server.startOrReloadService(resolved.patchedConfig, options: overrideOptions)
        withLock {
          self.activePorts = resolved.effectivePorts
        }
        TunnelPortResolver.writeEffectivePorts(resolved.effectivePorts, baseDir: baseDir)
        return resolved.effectivePorts
      } catch {
        guard TunnelPortResolver.isPortBindError(error), attempt < maxAttempts else {
          throw error
        }
        if let failedPort = TunnelPortResolver.extractFailedPort(from: error.localizedDescription) {
          excludedPorts.insert(failedPort)
        } else {
          if let mixed = resolved.effectivePorts.mixed { excludedPorts.insert(mixed) }
          if let clashApi = resolved.effectivePorts.clashApi { excludedPorts.insert(clashApi) }
        }
        TunnelFileLogger.appendExtensionLog(
          "WARN",
          "端口绑定冲突，第 \(attempt) 次尝试失败，排除 \(excludedPorts.sorted()) 后重试",
          baseDir: baseDir
        )
      }
    }
    throw makeError("端口自动回退失败")
  }

  private func loadRawConfig(baseDir: URL) throws -> String {
    let configURL = AppBundleConfig.activeConfigFileURL(base: baseDir)
    guard FileManager.default.fileExists(atPath: configURL.path) else {
      throw makeError("未找到生效配置文件：\(configURL.path)")
    }
    let rawConfig = try String(contentsOf: configURL, encoding: .utf8)
    guard !rawConfig.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw makeError("生效配置文件内容为空")
    }
    return rawConfig
  }

  private func teardownKernel() {
    let (server, interface) = withLock { () -> (LibboxCommandServer?, PacketTunnelPlatformInterface?) in
      let s = commandServer
      let i = platformInterface
      commandServer = nil
      platformInterface = nil
      activePorts = nil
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
