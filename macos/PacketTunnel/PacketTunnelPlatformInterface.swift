import CoreWLAN
import Foundation
import Libbox
import Network
import NetworkExtension
import UserNotifications

/// 桥接 sing-box `LibboxPlatformInterface` 与 `LibboxCommandServerHandler` 到 macOS `NEPacketTunnelProvider`。
final class PacketTunnelPlatformInterface: NSObject, LibboxPlatformInterfaceProtocol, LibboxCommandServerHandlerProtocol {
  private weak var tunnel: PacketTunnelProvider?
  private let baseDir: URL

  private var networkSettings: NEPacketTunnelNetworkSettings?
  private var nwMonitor: NWPathMonitor?
  private var lastNetworkPath: String?
  private let monitorLock = NSLock()
  private var startupMonitorSemaphore: DispatchSemaphore?
  private var startupAborted = false

  init(tunnel: PacketTunnelProvider, baseDir: URL) {
    self.tunnel = tunnel
    self.baseDir = baseDir
    super.init()
  }

  /// 收到停止/取消指令时立即中断启动期等待中的 `NWPathMonitor` 信号量，避免额外阻塞。
  func abortPendingStartup() {
    monitorLock.lock()
    startupAborted = true
    let sem = startupMonitorSemaphore
    startupMonitorSemaphore = nil
    let monitor = nwMonitor
    nwMonitor = nil
    monitorLock.unlock()

    monitor?.cancel()
    sem?.signal()
  }

  func reset() {
    networkSettings = nil
    abortPendingStartup()
    lastNetworkPath = nil
  }

  // MARK: - LibboxPlatformInterfaceProtocol

  func openTun(_ options: (any LibboxTunOptionsProtocol)?, ret0_: UnsafeMutablePointer<Int32>?) throws {
    try runBlocking { [self] in
      try await self.openTunAsync(options, ret0_)
    }
  }

  private func openTunAsync(
    _ options: (any LibboxTunOptionsProtocol)?,
    _ ret0_: UnsafeMutablePointer<Int32>?
  ) async throws {
    guard let tunnel else {
      throw makeError("PacketTunnelProvider 已释放")
    }
    guard let options else {
      throw makeError("TUN 配置参数为空")
    }
    guard let ret0_ else {
      throw makeError("TUN 返回指针为空")
    }

    let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
    settings.mtu = NSNumber(value: options.getMTU())

    var ipv4Addresses: [String] = []
    var ipv4Masks: [String] = []
    var ipv4Prefixes: [LibboxRoutePrefix] = []
    if let iter = options.getInet4Address() {
      while iter.hasNext() {
        if let prefix = iter.next() {
          ipv4Addresses.append(prefix.address())
          ipv4Masks.append(prefix.mask())
          ipv4Prefixes.append(prefix)
        }
      }
    }

    var ipv6Addresses: [String] = []
    var ipv6PrefixLengths: [NSNumber] = []
    if let iter = options.getInet6Address() {
      while iter.hasNext() {
        if let prefix = iter.next() {
          ipv6Addresses.append(prefix.address())
          ipv6PrefixLengths.append(NSNumber(value: prefix.prefix()))
        }
      }
    }

    if options.getAutoRoute() {
      var dnsSettings: NEDNSSettings?
      if options.getDNSMode()?.value != LibboxDNSModeDisabled {
        let dnsIter = try options.getDNSServerAddress()
        var dnsServers: [String] = []
        while dnsIter.hasNext() {
          dnsServers.append(dnsIter.next())
        }
        if !dnsServers.isEmpty {
          dnsSettings = NEDNSSettings(servers: dnsServers)
        }
      }

      var hasDefaultRoute = false
      if !ipv4Addresses.isEmpty {
        let ipv4Settings = NEIPv4Settings(addresses: ipv4Addresses, subnetMasks: ipv4Masks)
        var ipv4Routes: [NEIPv4Route] = []
        var ipv4ExcludeRoutes: [NEIPv4Route] = []

        if let routeIter = options.getInet4RouteAddress(), routeIter.hasNext() {
          while routeIter.hasNext() {
            if let prefix = routeIter.next() {
              ipv4Routes.append(
                NEIPv4Route(destinationAddress: prefix.address(), subnetMask: prefix.mask())
              )
            }
          }
        } else {
          ipv4Routes.append(NEIPv4Route.default())
        }

        if let excludeIter = options.getInet4RouteExcludeAddress() {
          while excludeIter.hasNext() {
            if let prefix = excludeIter.next() {
              ipv4ExcludeRoutes.append(
                NEIPv4Route(destinationAddress: prefix.address(), subnetMask: prefix.mask())
              )
            }
          }
        }

        hasDefaultRoute = ipv4Routes.contains {
          $0.destinationAddress == "0.0.0.0" && $0.destinationSubnetMask == "0.0.0.0"
        }
        ipv4Settings.includedRoutes = ipv4Routes
        ipv4Settings.excludedRoutes = ipv4ExcludeRoutes
        settings.ipv4Settings = ipv4Settings
      }

      if !ipv6Addresses.isEmpty {
        let ipv6Settings = NEIPv6Settings(
          addresses: ipv6Addresses,
          networkPrefixLengths: ipv6PrefixLengths
        )
        var ipv6Routes: [NEIPv6Route] = []
        var ipv6ExcludeRoutes: [NEIPv6Route] = []

        if let routeIter = options.getInet6RouteAddress(), routeIter.hasNext() {
          while routeIter.hasNext() {
            if let prefix = routeIter.next() {
              ipv6Routes.append(
                NEIPv6Route(
                  destinationAddress: prefix.address(),
                  networkPrefixLength: NSNumber(value: prefix.prefix())
                )
              )
            }
          }
        } else {
          ipv6Routes.append(NEIPv6Route.default())
        }

        if let excludeIter = options.getInet6RouteExcludeAddress() {
          while excludeIter.hasNext() {
            if let prefix = excludeIter.next() {
              ipv6ExcludeRoutes.append(
                NEIPv6Route(
                  destinationAddress: prefix.address(),
                  networkPrefixLength: NSNumber(value: prefix.prefix())
                )
              )
            }
          }
        }

        ipv6Settings.includedRoutes = ipv6Routes
        ipv6Settings.excludedRoutes = ipv6ExcludeRoutes
        settings.ipv6Settings = ipv6Settings
      }

      if !hasDefaultRoute {
        dnsSettings?.matchDomains = [""]
        dnsSettings?.matchDomainsNoSearch = true
      }
      settings.dnsSettings = dnsSettings
    } else {
      if !ipv4Addresses.isEmpty {
        let ipv4Settings = NEIPv4Settings(addresses: ipv4Addresses, subnetMasks: ipv4Masks)
        var ipv4Routes: [NEIPv4Route] = []
        for prefix in ipv4Prefixes where prefix.prefix() < 32 {
          var address = in_addr()
          var mask = in_addr()
          if inet_pton(AF_INET, prefix.address(), &address) == 1,
             inet_pton(AF_INET, prefix.mask(), &mask) == 1 {
            var maskedAddress = in_addr(s_addr: address.s_addr & mask.s_addr)
            withUnsafeTemporaryAllocation(of: CChar.self, capacity: Int(INET_ADDRSTRLEN)) { buffer in
              if let baseAddress = buffer.baseAddress,
                 inet_ntop(AF_INET, &maskedAddress, baseAddress, socklen_t(INET_ADDRSTRLEN)) != nil {
                ipv4Routes.append(
                  NEIPv4Route(
                    destinationAddress: String(cString: baseAddress),
                    subnetMask: prefix.mask()
                  )
                )
              }
            }
          }
        }
        ipv4Settings.includedRoutes = ipv4Routes
        settings.ipv4Settings = ipv4Settings
      }
      if !ipv6Addresses.isEmpty {
        settings.ipv6Settings = NEIPv6Settings(
          addresses: ipv6Addresses,
          networkPrefixLengths: ipv6PrefixLengths
        )
      }
    }

    // 支持 sing-box 配置中的 tun.platform.http_proxy → NEProxySettings
    if options.isHTTPProxyEnabled() {
      let proxySettings = NEProxySettings()
      let proxyServer = NEProxyServer(
        address: options.getHTTPProxyServer(),
        port: Int(options.getHTTPProxyServerPort())
      )
      proxySettings.httpServer = proxyServer
      proxySettings.httpsServer = proxyServer
      proxySettings.httpEnabled = true
      proxySettings.httpsEnabled = true

      if let bypassIter = options.getHTTPProxyBypassDomain() {
        var bypassDomains: [String] = []
        while bypassIter.hasNext() {
          bypassDomains.append(bypassIter.next())
        }
        if !bypassDomains.isEmpty {
          proxySettings.exceptionList = bypassDomains
        }
      }
      if let matchIter = options.getHTTPProxyMatchDomain() {
        var matchDomains: [String] = []
        while matchIter.hasNext() {
          matchDomains.append(matchIter.next())
        }
        if !matchDomains.isEmpty {
          proxySettings.matchDomains = matchDomains
        }
      }
      settings.proxySettings = proxySettings
    }

    if tunnel.isStopRequested {
      throw makeError("连接已取消")
    }
    networkSettings = settings
    try await tunnel.setTunnelNetworkSettings(settings)
    if tunnel.isStopRequested {
      throw makeError("连接已取消")
    }

    if let tunFd = tunnel.packetFlow.value(forKeyPath: "socket.fileDescriptor") as? Int32, tunFd >= 0 {
      ret0_.pointee = tunFd
      return
    }
    let tunFdFromLoop = LibboxGetTunnelFileDescriptor()
    if tunFdFromLoop != -1 {
      ret0_.pointee = tunFdFromLoop
    } else {
      throw makeError("无法获取 utun 文件描述符")
    }
  }

  func usePlatformAutoDetectControl() -> Bool {
    false
  }

  func autoDetectControl(_ fd: Int32) throws {}

  func findConnectionOwner(
    _ ipProtocol: Int32,
    sourceAddress: String?,
    sourcePort: Int32,
    destinationAddress: String?,
    destinationPort: Int32
  ) throws -> LibboxConnectionOwner {
    throw makeError("App Extension 沙盒不支持 findConnectionOwner")
  }

  func startDefaultInterfaceMonitor(_ listener: (any LibboxInterfaceUpdateListenerProtocol)?) throws {
    guard let listener else { return }
    if tunnel?.isStopRequested == true {
      throw makeError("连接已取消")
    }
    let monitor = NWPathMonitor()
    let semaphore = DispatchSemaphore(value: 0)
    monitorLock.lock()
    if startupAborted {
      monitorLock.unlock()
      throw makeError("连接已取消")
    }
    nwMonitor = monitor
    startupMonitorSemaphore = semaphore
    monitorLock.unlock()

    var signaled = false
    monitor.pathUpdateHandler = { [weak self] path in
      self?.onUpdateDefaultInterface(listener, path)
      if !signaled {
        signaled = true
        semaphore.signal()
      }
    }
    monitor.start(queue: DispatchQueue.global(qos: .utility))
    _ = semaphore.wait(timeout: .now() + 5)

    monitorLock.lock()
    if startupMonitorSemaphore === semaphore {
      startupMonitorSemaphore = nil
    }
    monitorLock.unlock()
  }

  func closeDefaultInterfaceMonitor(_ listener: (any LibboxInterfaceUpdateListenerProtocol)?) throws {
    monitorLock.lock()
    let monitor = nwMonitor
    nwMonitor = nil
    let sem = startupMonitorSemaphore
    startupMonitorSemaphore = nil
    monitorLock.unlock()
    monitor?.cancel()
    sem?.signal()
    lastNetworkPath = nil
  }

  func getInterfaces() throws -> any LibboxNetworkInterfaceIteratorProtocol {
    guard let nwMonitor else {
      throw makeError("NWPathMonitor 尚未启动")
    }
    let path = nwMonitor.currentPath
    if path.status == .unsatisfied {
      return NetworkInterfaceIterator([])
    }
    var list: [LibboxNetworkInterface] = []
    for item in path.availableInterfaces {
      let iface = LibboxNetworkInterface()
      iface.name = item.name
      iface.index = Int32(item.index)
      switch item.type {
      case .wifi:
        iface.type = LibboxInterfaceTypeWIFI
      case .cellular:
        iface.type = LibboxInterfaceTypeCellular
      case .wiredEthernet:
        iface.type = LibboxInterfaceTypeEthernet
      default:
        iface.type = LibboxInterfaceTypeOther
      }
      list.append(iface)
    }
    return NetworkInterfaceIterator(list)
  }

  func underNetworkExtension() -> Bool {
    true
  }

  func underAppStore() -> Bool {
    true
  }

  func includeAllNetworks() -> Bool {
    false
  }

  func clearDNSCache() {
    guard let tunnel, let networkSettings else { return }
    try? runBlocking {
      tunnel.reasserting = true
      defer { tunnel.reasserting = false }
      try? await tunnel.setTunnelNetworkSettings(nil)
      try? await tunnel.setTunnelNetworkSettings(networkSettings)
    }
  }

  func readWIFIState() -> LibboxWIFIState? {
    guard let interface = CWWiFiClient.shared().interface(),
          let ssid = interface.ssid(),
          let bssid = interface.bssid() else {
      return nil
    }
    return LibboxWIFIState(ssid, wifiBSSID: bssid)
  }

  func send(_ notification: LibboxNotification?) throws {
    guard let notification else { return }
    let content = UNMutableNotificationContent()
    content.title = notification.title
    content.subtitle = notification.subtitle
    content.body = notification.body
    let request = UNNotificationRequest(
      identifier: notification.identifier,
      content: content,
      trigger: nil
    )
    UNUserNotificationCenter.current().add(request)
  }

  func cancelNotification(_ identifier: String?, typeID: Int32) throws {
    guard let identifier else { return }
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [identifier])
    center.removeDeliveredNotifications(withIdentifiers: [identifier])
  }

  func startNeighborMonitor(_ listener: (any LibboxNeighborUpdateListenerProtocol)?) throws {}

  func closeNeighborMonitor(_ listener: (any LibboxNeighborUpdateListenerProtocol)?) throws {}

  func registerMyInterface(_ name: String?) {}

  func localDNSTransport() -> (any LibboxLocalDNSTransportProtocol)? {
    nil
  }

  func usePlatformShell() -> Bool {
    false
  }

  func checkPlatformShell() throws {
    throw makeError("macOS App Extension 不支持 platform shell")
  }

  func openShellSession(
    _ user: LibboxPlatformUser?,
    command: String?,
    environ: (any LibboxStringIteratorProtocol)?,
    term: String?,
    rows: Int32,
    cols: Int32
  ) throws -> any LibboxShellSessionProtocol {
    throw makeError("macOS App Extension 不支持 openShellSession")
  }

  func lookupUser(_ username: String?) throws -> LibboxPlatformUser {
    throw makeError("macOS App Extension 不支持 lookupUser")
  }

  func readSystemSSHHostKey(_ error: NSErrorPointer) -> String {
    error?.pointee = makeError("macOS App Extension 不支持 readSystemSSHHostKey")
    return ""
  }

  func lookupSFTPServer(_ error: NSErrorPointer) -> String {
    error?.pointee = makeError("macOS App Extension 不支持 lookupSFTPServer")
    return ""
  }

  func tailscaleHostname() -> String {
    Host.current().localizedName ?? "macOS"
  }

  func usePlatformBridge() -> Bool {
    false
  }

  func createBridge(_ options: LibboxBridgeOptions?) throws -> any LibboxBridgeSessionProtocol {
    throw makeError("macOS App Extension 不支持 createBridge")
  }

  // MARK: - LibboxCommandServerHandlerProtocol

  func connectSSHAgent(_ ret0_: UnsafeMutablePointer<Int32>?) throws {
    throw makeError("macOS App Extension 不支持 SSH Agent 转发")
  }

  func serviceReload() throws {
    guard let tunnel else { return }
    try runBlocking {
      try await tunnel.reloadService()
    }
  }

  func serviceStop() throws {
    tunnel?.stopServiceFromKernel()
  }

  func getSystemProxyStatus() throws -> LibboxSystemProxyStatus {
    let status = LibboxSystemProxyStatus()
    guard let proxySettings = networkSettings?.proxySettings,
          proxySettings.httpServer != nil else {
      return status
    }
    status.available = true
    status.enabled = proxySettings.httpEnabled
    return status
  }

  func setSystemProxyEnabled(_ enabled: Bool) throws {
    guard let tunnel,
          let networkSettings,
          let proxySettings = networkSettings.proxySettings,
          proxySettings.httpServer != nil else {
      return
    }
    if proxySettings.httpEnabled == enabled {
      return
    }
    proxySettings.httpEnabled = enabled
    proxySettings.httpsEnabled = enabled
    networkSettings.proxySettings = proxySettings
    try runBlocking {
      try await tunnel.setTunnelNetworkSettings(networkSettings)
    }
  }

  func triggerNativeCrash() throws {
    throw makeError("不允许在生产扩展中触发原生崩溃")
  }

  func writeDebugMessage(_ message: String?) {
    // 内核日志已由 sing-box 经 `log.output` 独占写入 `<AppGroup>/Logs/box.log`
    // 并经 CommandServer 推送实时流；此处不再重复写文件或向系统 os.Logger 输出，
    // 避免双句柄并发写盘及向 macOS Unified Log 泄露访问域名。
  }

  // MARK: - Private Helpers

  private func onUpdateDefaultInterface(
    _ listener: any LibboxInterfaceUpdateListenerProtocol,
    _ path: Network.NWPath
  ) {
    let networkPath = describeNetworkPath(path)
    listener.updateNetworkPath(networkPath)
    if networkPath == lastNetworkPath {
      return
    }
    lastNetworkPath = networkPath
    guard path.status != .unsatisfied,
          let defaultInterface = path.availableInterfaces.first else {
      listener.updateDefaultInterface("", interfaceIndex: -1, isExpensive: false, isConstrained: false)
      return
    }
    listener.updateDefaultInterface(
      defaultInterface.name,
      interfaceIndex: Int32(defaultInterface.index),
      isExpensive: path.isExpensive,
      isConstrained: path.isConstrained
    )
  }

  private func describeNetworkPath(_ path: Network.NWPath) -> String {
    var parts: [String] = []
    switch path.status {
    case .satisfied:
      parts.append("satisfied")
    case .unsatisfied:
      parts.append("unsatisfied(\(path.unsatisfiedReason))")
    case .requiresConnection:
      parts.append("requiresConnection")
    @unknown default:
      parts.append("unknown")
    }
    if !path.availableInterfaces.isEmpty {
      let names = path.availableInterfaces.map { "\($0.name)#\($0.index)" }.joined(separator: ",")
      parts.append("interfaces=\(names)")
    }
    return parts.joined(separator: " ")
  }

  private func makeError(_ message: String) -> NSError {
    NSError(
      domain: "PacketTunnelPlatformInterface",
      code: -1,
      userInfo: [NSLocalizedDescriptionKey: message]
    )
  }

  private func runBlocking(_ block: @escaping () async throws -> Void) throws {
    let semaphore = DispatchSemaphore(value: 0)
    var capturedError: Error?
    Task.detached {
      do {
        try await block()
      } catch {
        capturedError = error
      }
      semaphore.signal()
    }
    semaphore.wait()
    if let capturedError {
      throw capturedError
    }
  }
}

private final class NetworkInterfaceIterator: NSObject, LibboxNetworkInterfaceIteratorProtocol {
  private var iterator: IndexingIterator<[LibboxNetworkInterface]>
  private var current: LibboxNetworkInterface?

  init(_ items: [LibboxNetworkInterface]) {
    self.iterator = items.makeIterator()
    super.init()
  }

  func hasNext() -> Bool {
    current = iterator.next()
    return current != nil
  }

  func next() -> LibboxNetworkInterface? {
    current
  }
}
