import Darwin
import Foundation

/// PacketTunnel 扩展侧实际生效的本地监听端口快照（写入 `<AppGroup>/effective_ports.json`）。
struct EffectivePorts: Codable, Equatable {
  let mixed: Int?
  let clashApi: Int?
}

/// macOS `PacketTunnel` 扩展侧端口冲突检测与自动回退器。
///
/// 宿主 `Runner` 在 Release 沙盒下无 `com.apple.security.network.server` 权限，
/// 而 `PacketTunnel` 扩展拥有该权限且同时覆盖「系统设置 VPN 开关直启」路径，
/// 因此端口探测与配置改写统一在扩展内完成，并通过 `<AppGroup>/effective_ports.json`
/// 回传给宿主 App 展示与节点测速使用。
enum TunnelPortResolver {
  /// 与 Windows 端 `PortResolver` 一致的候选端口序列。
  static let mixedCandidates: [Int] = [7890, 7897, 8890, 8891, 8892, 8899, 10800]
  static let clashApiCandidates: [Int] = [9090, 9091, 9092, 9097, 9099]

  private static let minPort = 1024
  private static let maxPort = 65535

  /// 探测 `port` 在本机是否空闲可绑定：依次检测 `127.0.0.1`、`0.0.0.0` 及 `[::1]`，
  /// 避免 macOS BSD `SO_REUSEADDR` 在其他进程监听 `0.0.0.0:port` / `[::]:port` 时漏判冲突。
  static func isPortAvailable(_ port: Int) -> Bool {
    guard (minPort...maxPort).contains(port) else { return false }
    guard canBindIPv4(port: port, address: INADDR_LOOPBACK.bigEndian) else { return false }
    guard canBindIPv4(port: port, address: INADDR_ANY.bigEndian) else { return false }
    guard canBindIPv6Loopback(port: port) else { return false }
    return true
  }

  /// 由操作系统分配一个随机空闲端口。
  static func allocateEphemeralPort() throws -> Int {
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    guard fd >= 0 else {
      throw makeError("创建探测套接字失败（errno=\(errno)）")
    }
    defer { close(fd) }

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = 0
    addr.sin_addr = in_addr(s_addr: INADDR_LOOPBACK.bigEndian)

    let bindResult = withUnsafePointer(to: &addr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
      }
    }
    guard bindResult == 0 else {
      throw makeError("分配随机空闲端口失败（errno=\(errno)）")
    }

    var boundAddr = sockaddr_in()
    var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
    let nameResult = withUnsafeMutablePointer(to: &boundAddr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        getsockname(fd, $0, &addrLen)
      }
    }
    guard nameResult == 0 else {
      throw makeError("读取随机端口失败（errno=\(errno)）")
    }
    return Int(UInt16(bigEndian: boundAddr.sin_port))
  }

  /// 注入 `log.output` 并解析/改写配置中的 mixed 与 Clash API 端口。
  ///
  /// - `activePorts == nil`（首次启动）：按 `preferred → lastEffective → candidates → 随机` 选取可用端口。
  /// - `activePorts != nil`（热重载）：若 `preferred == active`（且未在 `excludedPorts` 中），
  ///   直接沿用当前扩展自身持有的端口；若用户修改了端口则探测新端口，新端口被占时优先回退至 `active`。
  static func resolveAndPatch(
    configContent: String,
    logFileURL: URL,
    lastEffective: EffectivePorts?,
    activePorts: EffectivePorts?,
    excludedPorts: Set<Int> = [],
    probe: (Int) -> Bool = isPortAvailable,
    randomFreePort: () throws -> Int = allocateEphemeralPort
  ) throws -> (patchedConfig: String, effectivePorts: EffectivePorts) {
    guard let data = configContent.data(using: .utf8),
          var root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
      throw makeError("配置文件 JSON 格式无效")
    }

    var logSection = (root["log"] as? [String: Any]) ?? [:]
    logSection["output"] = logFileURL.path
    root["log"] = logSection

    let preferredMixed = readMixedPort(from: root)
    let preferredClashApi = readClashApiPort(from: root)

    let resolvedMixed: Int?
    if let preferredMixed {
      resolvedMixed = try resolveSinglePort(
        preferred: preferredMixed,
        lastEffective: lastEffective?.mixed,
        active: activePorts?.mixed,
        candidates: mixedCandidates,
        reserved: excludedPorts,
        probe: probe,
        randomFreePort: randomFreePort
      )
    } else {
      resolvedMixed = nil
    }

    var clashReserved = excludedPorts
    if let resolvedMixed {
      clashReserved.insert(resolvedMixed)
    }

    let resolvedClashApi: Int?
    if let preferredClashApi {
      resolvedClashApi = try resolveSinglePort(
        preferred: preferredClashApi,
        lastEffective: lastEffective?.clashApi,
        active: activePorts?.clashApi,
        candidates: clashApiCandidates,
        reserved: clashReserved,
        probe: probe,
        randomFreePort: randomFreePort
      )
    } else {
      resolvedClashApi = nil
    }

    if let resolvedMixed {
      patchMixedPort(in: &root, oldPreferred: preferredMixed, newPort: resolvedMixed)
    }
    if let resolvedClashApi {
      patchClashApiPort(in: &root, newPort: resolvedClashApi)
    }

    let patchedData = try JSONSerialization.data(withJSONObject: root, options: [])
    guard let patched = String(data: patchedData, encoding: .utf8) else {
      throw makeError("序列化配置文件失败")
    }
    return (patched, EffectivePorts(mixed: resolvedMixed, clashApi: resolvedClashApi))
  }

  /// 判断错误是否为端口占用导致的绑定失败。
  static func isPortBindError(_ error: Error) -> Bool {
    let lower = error.localizedDescription.lowercased()
    return lower.contains("bind:") && lower.contains("address already in use")
  }

  /// 从 sing-box 绑定错误文本（如 `listen tcp 127.0.0.1:8890: bind: address already in use`）提取端口号。
  static func extractFailedPort(from message: String) -> Int? {
    let pattern = #":(\d{2,5}):\s*bind:"#
    guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
      return nil
    }
    let range = NSRange(message.startIndex..., in: message)
    guard let match = regex.firstMatch(in: message, range: range),
          match.numberOfRanges > 1,
          let portRange = Range(match.range(at: 1), in: message) else {
      return nil
    }
    return Int(message[portRange])
  }

  static func readEffectivePorts(baseDir: URL) -> EffectivePorts? {
    let url = AppBundleConfig.effectivePortsFileURL(base: baseDir)
    guard let data = try? Data(contentsOf: url) else { return nil }
    return try? JSONDecoder().decode(EffectivePorts.self, from: data)
  }

  static func writeEffectivePorts(_ ports: EffectivePorts, baseDir: URL) {
    let url = AppBundleConfig.effectivePortsFileURL(base: baseDir)
    guard let data = try? JSONEncoder().encode(ports) else { return }
    try? data.write(to: url, options: .atomic)
  }

  static func clearEffectivePorts(baseDir: URL) {
    let url = AppBundleConfig.effectivePortsFileURL(base: baseDir)
    try? FileManager.default.removeItem(at: url)
  }

  // MARK: - Private Helpers

  private static func resolveSinglePort(
    preferred: Int,
    lastEffective: Int?,
    active: Int?,
    candidates: [Int],
    reserved: Set<Int>,
    probe: (Int) -> Bool,
    randomFreePort: () throws -> Int
  ) throws -> Int {
    // 热重载场景：当前扩展正持有 active 端口，startOrReloadService 会先关闭旧服务再重新绑定，
    // 因此当 preferred == active 且未被排除时直接沿用，不对自身持有的端口做外部占用探测。
    if let active {
      if preferred == active && isUsable(active, reserved: reserved) {
        return active
      }
      if isUsable(preferred, reserved: reserved) && probe(preferred) {
        return preferred
      }
      if isUsable(active, reserved: reserved) {
        return active
      }
    }

    var seen = Set<Int>()
    var ordered: [Int] = [preferred]
    if let lastEffective {
      ordered.append(lastEffective)
    }
    ordered.append(contentsOf: candidates)

    for port in ordered {
      guard isUsable(port, reserved: reserved), seen.insert(port).inserted else {
        continue
      }
      if probe(port) {
        return port
      }
    }

    let randomPort = try randomFreePort()
    if isUsable(randomPort, reserved: reserved) {
      return randomPort
    }
    throw makeError("无可用端口（随机端口 \(randomPort) 不可用）")
  }

  private static func isUsable(_ port: Int, reserved: Set<Int>) -> Bool {
    (minPort...maxPort).contains(port) && !reserved.contains(port)
  }

  private static func readMixedPort(from config: [String: Any]) -> Int? {
    guard let inbounds = config["inbounds"] as? [[String: Any]] else { return nil }
    for inbound in inbounds where (inbound["type"] as? String) == "mixed" {
      if let port = inbound["listen_port"] as? Int {
        return port
      }
    }
    return nil
  }

  private static func readClashApiPort(from config: [String: Any]) -> Int? {
    guard let experimental = config["experimental"] as? [String: Any],
          let clashApi = experimental["clash_api"] as? [String: Any],
          let controller = clashApi["external_controller"] as? String,
          let sep = controller.lastIndex(of: ":") else {
      return nil
    }
    return Int(controller[controller.index(after: sep)...])
  }

  private static func patchMixedPort(in config: inout [String: Any], oldPreferred: Int?, newPort: Int) {
    guard var inbounds = config["inbounds"] as? [[String: Any]] else { return }
    for idx in inbounds.indices {
      let type = inbounds[idx]["type"] as? String
      if type == "mixed" {
        inbounds[idx]["listen_port"] = newPort
      } else if type == "tun",
                let oldPreferred,
                var platform = inbounds[idx]["platform"] as? [String: Any],
                var httpProxy = platform["http_proxy"] as? [String: Any],
                (httpProxy["server"] as? String) == "127.0.0.1",
                (httpProxy["server_port"] as? Int) == oldPreferred {
        httpProxy["server_port"] = newPort
        platform["http_proxy"] = httpProxy
        inbounds[idx]["platform"] = platform
      }
    }
    config["inbounds"] = inbounds
  }

  private static func patchClashApiPort(in config: inout [String: Any], newPort: Int) {
    guard var experimental = config["experimental"] as? [String: Any],
          var clashApi = experimental["clash_api"] as? [String: Any],
          let controller = clashApi["external_controller"] as? String,
          let sep = controller.lastIndex(of: ":"),
          Int(controller[controller.index(after: sep)...]) != nil else {
      return
    }
    let prefix = controller[...sep]
    clashApi["external_controller"] = "\(prefix)\(newPort)"
    experimental["clash_api"] = clashApi
    config["experimental"] = experimental
  }

  private static func canBindIPv4(port: Int, address: in_addr_t) -> Bool {
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    guard fd >= 0 else { return false }
    defer { close(fd) }

    var reuse: Int32 = 1
    _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = UInt16(port).bigEndian
    addr.sin_addr = in_addr(s_addr: address)

    let bindRes = withUnsafePointer(to: &addr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
      }
    }
    guard bindRes == 0 else { return false }
    return listen(fd, 1) == 0
  }

  private static func canBindIPv6Loopback(port: Int) -> Bool {
    let fd = socket(AF_INET6, SOCK_STREAM, 0)
    guard fd >= 0 else {
      return errno == EAFNOSUPPORT || errno == EPROTONOSUPPORT
    }
    defer { close(fd) }

    var reuse: Int32 = 1
    _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
    var v6Only: Int32 = 1
    _ = setsockopt(fd, IPPROTO_IPV6, IPV6_V6ONLY, &v6Only, socklen_t(MemoryLayout<Int32>.size))

    var addr = sockaddr_in6()
    addr.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
    addr.sin6_family = sa_family_t(AF_INET6)
    addr.sin6_port = UInt16(port).bigEndian
    addr.sin6_addr = in6addr_loopback

    let bindRes = withUnsafePointer(to: &addr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in6>.size))
      }
    }
    if bindRes != 0 {
      return errno != EADDRINUSE
    }
    if listen(fd, 1) != 0 {
      return errno != EADDRINUSE
    }
    return true
  }

  private static func makeError(_ message: String) -> NSError {
    NSError(
      domain: "TunnelPortResolver",
      code: -1,
      userInfo: [NSLocalizedDescriptionKey: message]
    )
  }
}
