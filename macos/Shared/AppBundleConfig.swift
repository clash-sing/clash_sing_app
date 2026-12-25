import Foundation

/// 统一从 Info.plist 读取构建期注入的 Bundle / Team / App Group 标识，
/// 避免在 Swift 代码中硬编码账号与包名，支持个人账号与公司账号零代码改动切换。
enum AppBundleConfig {
  /// 主 App 基础 Bundle ID（对应 xcconfig 中的 BASE_BUNDLE_IDENTIFIER）
  static let baseBundleIdentifier: String = requiredInfoString(forKey: "BaseBundleIdentifier")

  /// 隧道扩展 Bundle ID（对应 xcconfig 中的 PACKET_TUNNEL_BUNDLE_IDENTIFIER）
  static let packetTunnelBundleIdentifier: String = requiredInfoString(
    forKey: "PacketTunnelBundleIdentifier"
  )

  /// 签名 Team ID（未配置签名时为空字符串）
  static let teamIdentifier: String = (Bundle.main.object(forInfoDictionaryKey: "AppTeamIdentifier") as? String ?? "")
    .trimmingCharacters(in: .whitespacesAndNewlines)

  /// macOS App Group 标识（格式：<TeamID>.<BASE_BUNDLE_IDENTIFIER>）
  /// 与 .entitlements 中的 $(TeamIdentifierPrefix)$(BASE_BUNDLE_IDENTIFIER) 保持一致。
  static let appGroupIdentifier: String = {
    let raw = (Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    if !raw.isEmpty && !raw.hasPrefix(".") {
      return raw
    }
    if !teamIdentifier.isEmpty {
      return "\(teamIdentifier).\(baseBundleIdentifier)"
    }
    return baseBundleIdentifier
  }()

  /// 主 App 与 PacketTunnel 扩展共享的 App Group 容器目录
  static var sharedContainerURL: URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupIdentifier)
  }

  /// 解析主 App 与 PacketTunnel 扩展共享根目录；若未签名或容器不可写则降级到用户 Documents 目录。
  static func resolveSharedDirectoryURL() -> URL {
    let fm = FileManager.default
    if let containerURL = sharedContainerURL, ensureWritableDirectory(containerURL) {
      return containerURL
    }
    let fallback = fm.urls(for: .documentDirectory, in: .userDomainMask).first
      ?? fm.temporaryDirectory
    _ = ensureWritableDirectory(fallback)
    return fallback
  }

  /// sing-box 内核工作目录（缓存 / cache.db 等）
  static func workingDirectoryURL(base: URL) -> URL {
    base.appendingPathComponent("working", isDirectory: true)
  }

  /// sing-box 内核临时目录
  static func tempDirectoryURL(base: URL) -> URL {
    base.appendingPathComponent("temp", isDirectory: true)
  }

  /// 滚动日志目录（`<AppGroup>/Logs/`）
  static func logsDirectoryURL(base: URL) -> URL {
    base.appendingPathComponent("Logs", isDirectory: true)
  }

  /// 当前 sing-box 内核独占日志文件路径（`<AppGroup>/Logs/box.log`）
  static func boxLogFileURL(base: URL) -> URL {
    logsDirectoryURL(base: base).appendingPathComponent("box.log", isDirectory: false)
  }

  /// 轮转保留的上一份内核日志路径（`<AppGroup>/Logs/box.prev.log`）
  static func prevBoxLogFileURL(base: URL) -> URL {
    logsDirectoryURL(base: base).appendingPathComponent("box.prev.log", isDirectory: false)
  }

  /// PacketTunnel 扩展生命周期日志文件路径（`<AppGroup>/Logs/extension.log`，与内核 `box.log` 分离）
  static func extensionLogFileURL(base: URL) -> URL {
    logsDirectoryURL(base: base).appendingPathComponent("extension.log", isDirectory: false)
  }

  /// 轮转保留的上一份扩展日志路径（`<AppGroup>/Logs/extension.prev.log`）
  static func prevExtensionLogFileURL(base: URL) -> URL {
    logsDirectoryURL(base: base).appendingPathComponent("extension.prev.log", isDirectory: false)
  }

  /// Dart 端生成的当前生效配置路径（`<AppGroup>/using_config.json`，与 `CoreStorage` 保持一致）
  static func activeConfigFileURL(base: URL) -> URL {
    base.appendingPathComponent("using_config.json", isDirectory: false)
  }

  /// 扩展侧写入的结构化启动/运行错误文件路径（`<AppGroup>/last_tunnel_error.json`）
  static func lastTunnelErrorFileURL(base: URL) -> URL {
    base.appendingPathComponent("last_tunnel_error.json", isDirectory: false)
  }

  /// 扩展侧写入的当前实际生效端口快照路径（`<AppGroup>/effective_ports.json`）
  static func effectivePortsFileURL(base: URL) -> URL {
    base.appendingPathComponent("effective_ports.json", isDirectory: false)
  }

  @discardableResult
  static func ensureWritableDirectory(_ url: URL) -> Bool {
    let fm = FileManager.default
    do {
      if !fm.fileExists(atPath: url.path) {
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
      }
      // 不使用 FileManager.isWritableFile(atPath:)：该方法忽略 macOS App Sandbox 动态扩展，
      // 对 App Group 容器根目录会误判为不可写；改为真实写入并立即删除唯一探针文件。
      let probeURL = url.appendingPathComponent(".probe_\(UUID().uuidString)", isDirectory: false)
      try Data().write(to: probeURL, options: .atomic)
      try? fm.removeItem(at: probeURL)
      return true
    } catch {
      return false
    }
  }

  private static func requiredInfoString(forKey key: String) -> String {
    guard
      let value = Bundle.main.object(forInfoDictionaryKey: key) as? String,
      !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else {
      fatalError("Info.plist 缺少必需字段：\(key)")
    }
    return value
  }
}
