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
