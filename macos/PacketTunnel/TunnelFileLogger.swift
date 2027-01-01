import Foundation
import os.log

/// `PacketTunnel` 扩展侧滚动文件日志与结构化错误记录器：
/// - 轮转 `<AppGroup>/Logs/box.log` → `box.prev.log`（超过 2 MB 自动切分）；
/// - 注入 `log.output` 到 sing-box 配置 JSON，使内核同时写入文件并向 `CommandServer` 推送实时日志流；
/// - 异常退出前原子写入 `<AppGroup>/last_tunnel_error.json`，供宿主 App 在 `.disconnected` 时精准展示原因。
enum TunnelFileLogger {
  private static let maxLogBytes: UInt64 = 2 * 1024 * 1024
  private static let lock = NSLock()
  private static let osLogger = Logger(
    subsystem: Bundle.main.bundleIdentifier ?? "com.clashsing.app.PacketTunnel",
    category: "PacketTunnel"
  )

  private struct LastErrorPayload: Encodable {
    let code: String
    let message: String
    let timestamp: TimeInterval
  }

  /// 确保 `<AppGroup>/Logs/` 存在，并在 `box.log` / `extension.log` 超过阈值（默认 2 MB）时分别轮转为 `.prev.log`。
  static func rotateIfNeeded(baseDir: URL, maxBytes: UInt64 = maxLogBytes) {
    lock.lock()
    defer { lock.unlock() }

    let logsDir = AppBundleConfig.logsDirectoryURL(base: baseDir)
    _ = AppBundleConfig.ensureWritableDirectory(logsDir)

    rotateFileIfNeeded(
      current: AppBundleConfig.boxLogFileURL(base: baseDir),
      previous: AppBundleConfig.prevBoxLogFileURL(base: baseDir),
      maxBytes: maxBytes
    )
    rotateFileIfNeeded(
      current: AppBundleConfig.extensionLogFileURL(base: baseDir),
      previous: AppBundleConfig.prevExtensionLogFileURL(base: baseDir),
      maxBytes: maxBytes
    )
  }

  private static func rotateFileIfNeeded(current: URL, previous: URL, maxBytes: UInt64) {
    let fm = FileManager.default
    guard let attrs = try? fm.attributesOfItem(atPath: current.path),
          let fileSize = attrs[.size] as? UInt64,
          fileSize > maxBytes else {
      return
    }
    try? fm.removeItem(at: previous)
    try? fm.moveItem(at: current, to: previous)
  }

  /// 追加一条扩展生命周期日志到 `<AppGroup>/Logs/extension.log`（与内核独占的 `box.log` 分离）
  /// 并以默认私密级别输出到 `os.Logger`，避免路径、节点或域名明文写入系统日志。
  static func appendExtensionLog(_ level: String, _ message: String, baseDir: URL) {
    switch level.uppercased() {
    case "ERROR":
      osLogger.error("\(message, privacy: .private)")
    case "WARN":
      osLogger.warning("\(message, privacy: .private)")
    default:
      osLogger.info("\(message, privacy: .private)")
    }

    lock.lock()
    defer { lock.unlock() }

    let fm = FileManager.default
    let logsDir = AppBundleConfig.logsDirectoryURL(base: baseDir)
    _ = AppBundleConfig.ensureWritableDirectory(logsDir)

    let logURL = AppBundleConfig.extensionLogFileURL(base: baseDir)
    let timestamp = ISO8601DateFormatter().string(from: Date())
    let line = "[\(timestamp)] [PacketTunnel][\(level.uppercased())] \(message)\n"
    guard let data = line.data(using: .utf8) else { return }

    if fm.fileExists(atPath: logURL.path) {
      if let handle = try? FileHandle(forWritingTo: logURL) {
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
      }
    } else {
      try? data.write(to: logURL, options: .atomic)
    }
  }

  /// 向配置 JSON 的 `log` 段注入 `"output": "<AppGroup>/Logs/box.log"`，保留原有 `level` / `timestamp` 等字段。
  static func injectLogOutput(into configContent: String, logFileURL: URL) throws -> String {
    guard let data = configContent.data(using: .utf8),
          var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw NSError(
        domain: "PacketTunnel",
        code: -10,
        userInfo: [NSLocalizedDescriptionKey: "配置文件 JSON 格式无效"]
      )
    }

    var logSection = (root["log"] as? [String: Any]) ?? [:]
    logSection["output"] = logFileURL.path
    root["log"] = logSection

    let patchedData = try JSONSerialization.data(withJSONObject: root, options: [])
    guard let patched = String(data: patchedData, encoding: .utf8) else {
      throw NSError(
        domain: "PacketTunnel",
        code: -11,
        userInfo: [NSLocalizedDescriptionKey: "序列化配置文件失败"]
      )
    }
    return patched
  }

  /// 原子写入 `<AppGroup>/last_tunnel_error.json`。
  static func writeLastError(code: String, message: String, baseDir: URL) {
    let payload = LastErrorPayload(
      code: code,
      message: message,
      timestamp: Date().timeIntervalSince1970
    )
    guard let data = try? JSONEncoder().encode(payload) else { return }
    let errorURL = AppBundleConfig.lastTunnelErrorFileURL(base: baseDir)
    try? data.write(to: errorURL, options: .atomic)
  }

  /// 清除 `<AppGroup>/last_tunnel_error.json`。
  static func clearLastError(baseDir: URL) {
    let errorURL = AppBundleConfig.lastTunnelErrorFileURL(base: baseDir)
    try? FileManager.default.removeItem(at: errorURL)
  }
}
