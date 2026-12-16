import Foundation
import NetworkExtension
import os.log

/// macOS PacketTunnel 隧道扩展骨架（NEPacketTunnelProvider）。
/// 后续接入 Libbox.xcframework（sing-box 内核）时在此驱动 TUN 生命周期。
final class PacketTunnelProvider: NEPacketTunnelProvider {
  private let logger = Logger(
    subsystem: AppBundleConfig.packetTunnelBundleIdentifier,
    category: "PacketTunnel"
  )

  override func startTunnel(
    options: [String: NSObject]?,
    completionHandler: @escaping (Error?) -> Void
  ) {
    logger.info(
      "startTunnel invoked; bundleID=\(AppBundleConfig.packetTunnelBundleIdentifier, privacy: .public), appGroup=\(AppBundleConfig.appGroupIdentifier, privacy: .public)"
    )

    // 骨架占位：待接入 sing-box 内核后替换为真实的 setTunnelNetworkSettings 与 Libbox 启动流程
    let error = NSError(
      domain: AppBundleConfig.packetTunnelBundleIdentifier,
      code: -1,
      userInfo: [
        NSLocalizedDescriptionKey: "PacketTunnel 扩展骨架已拉起，尚未接入 sing-box 内核。"
      ]
    )
    completionHandler(error)
  }

  override func stopTunnel(
    with reason: NEProviderStopReason,
    completionHandler: @escaping () -> Void
  ) {
    logger.info("stopTunnel invoked; reason=\(reason.rawValue, privacy: .public)")
    completionHandler()
  }

  override func handleAppMessage(
    _ messageData: Data,
    completionHandler: ((Data?) -> Void)?
  ) {
    logger.debug("handleAppMessage received \(messageData.count, privacy: .public) bytes")
    completionHandler?(messageData)
  }

  override func sleep(completionHandler: @escaping () -> Void) {
    logger.info("sleep invoked")
    completionHandler()
  }

  override func wake() {
    logger.info("wake invoked")
  }
}
