import Cocoa
import Darwin
import FlutterMacOS
import XCTest

class RunnerTests: XCTestCase {

  func testDoesNotTerminateAfterLastWindowClosed() {
    guard let delegate = NSApplication.shared.delegate as? FlutterAppDelegate else {
      XCTFail("Expected NSApplication.shared.delegate to be FlutterAppDelegate")
      return
    }
    XCTAssertFalse(
      delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared),
      "Hiding the main window to the menu bar must not terminate the app"
    )
  }

  func testReopenRestoresHiddenMainWindow() {
    guard let delegate = NSApplication.shared.delegate as? FlutterAppDelegate else {
      XCTFail("Expected NSApplication.shared.delegate to be FlutterAppDelegate")
      return
    }
    guard let window = delegate.mainFlutterWindow else {
      XCTFail("Expected mainFlutterWindow to exist")
      return
    }

    window.orderOut(nil)
    XCTAssertFalse(window.isVisible)

    let handled = delegate.applicationShouldHandleReopen(
      NSApplication.shared,
      hasVisibleWindows: false
    )
    XCTAssertTrue(handled)
    XCTAssertTrue(window.isVisible)
  }

  func testAppendExtensionLogWritesOnlyToExtensionLog() throws {
    let tmpDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("tunnel_logger_test_\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    TunnelFileLogger.appendExtensionLog("INFO", "启动成功", baseDir: tmpDir)

    let extLog = AppBundleConfig.extensionLogFileURL(base: tmpDir)
    let boxLog = AppBundleConfig.boxLogFileURL(base: tmpDir)
    XCTAssertTrue(FileManager.default.fileExists(atPath: extLog.path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: boxLog.path))

    let content = try String(contentsOf: extLog, encoding: .utf8)
    XCTAssertTrue(content.contains("[PacketTunnel][INFO] 启动成功"))
  }

  func testRotateIfNeededRotatesBoxAndExtensionLogsIndependently() throws {
    let tmpDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("tunnel_rotate_test_\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let logsDir = AppBundleConfig.logsDirectoryURL(base: tmpDir)
    try FileManager.default.createDirectory(at: logsDir, withIntermediateDirectories: true)

    let boxLog = AppBundleConfig.boxLogFileURL(base: tmpDir)
    let prevBoxLog = AppBundleConfig.prevBoxLogFileURL(base: tmpDir)
    let extLog = AppBundleConfig.extensionLogFileURL(base: tmpDir)
    let prevExtLog = AppBundleConfig.prevExtensionLogFileURL(base: tmpDir)

    try Data(repeating: 0x41, count: 64).write(to: boxLog)
    try Data(repeating: 0x42, count: 64).write(to: extLog)

    TunnelFileLogger.rotateIfNeeded(baseDir: tmpDir, maxBytes: 32)

    XCTAssertFalse(FileManager.default.fileExists(atPath: boxLog.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: prevBoxLog.path))
    XCTAssertFalse(FileManager.default.fileExists(atPath: extLog.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: prevExtLog.path))
  }

  func testInjectLogOutputPreservesLogFields() throws {
    let tmpDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("tunnel_inject_test_\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let raw = #"{"log":{"level":"warn","timestamp":true},"inbounds":[]}"#
    let boxLog = AppBundleConfig.boxLogFileURL(base: tmpDir)
    let patched = try TunnelFileLogger.injectLogOutput(into: raw, logFileURL: boxLog)

    let data = try XCTUnwrap(patched.data(using: .utf8))
    let obj = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let log = try XCTUnwrap(obj["log"] as? [String: Any])
    XCTAssertEqual(log["output"] as? String, boxLog.path)
    XCTAssertEqual(log["level"] as? String, "warn")
    XCTAssertEqual(log["timestamp"] as? Bool, true)
  }

  func testPortResolverKeepsPreferredPortsWhenAvailable() throws {
    let tmpDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("tunnel_port_free_\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let raw = #"{"inbounds":[{"type":"mixed","tag":"mixed","listen":"127.0.0.1","listen_port":8890}],"experimental":{"clash_api":{"external_controller":"127.0.0.1:9090"}}}"#
    let boxLog = AppBundleConfig.boxLogFileURL(base: tmpDir)
    let result = try TunnelPortResolver.resolveAndPatch(
      configContent: raw,
      logFileURL: boxLog,
      lastEffective: nil,
      activePorts: nil,
      probe: { port in port == 8890 || port == 9090 }
    )
    XCTAssertEqual(result.effectivePorts, EffectivePorts(mixed: 8890, clashApi: 9090))
  }

  func testPortResolverFallsBackWhenRealSocketsOccupyPorts() throws {
    let tmpDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("tunnel_port_conflict_\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let (mixedFd, occupiedMixed) = try bindListeningSocket(address: INADDR_LOOPBACK.bigEndian)
    defer { close(mixedFd) }
    let (clashFd, occupiedClash) = try bindListeningSocket(address: INADDR_ANY.bigEndian)
    defer { close(clashFd) }

    XCTAssertFalse(TunnelPortResolver.isPortAvailable(occupiedMixed))
    XCTAssertFalse(TunnelPortResolver.isPortAvailable(occupiedClash))

    let raw = """
    {"inbounds":[{"type":"mixed","tag":"mixed","listen":"127.0.0.1","listen_port":\(occupiedMixed)}],"experimental":{"clash_api":{"external_controller":"127.0.0.1:\(occupiedClash)"}}}
    """
    let boxLog = AppBundleConfig.boxLogFileURL(base: tmpDir)
    let result = try TunnelPortResolver.resolveAndPatch(
      configContent: raw,
      logFileURL: boxLog,
      lastEffective: nil,
      activePorts: nil
    )

    let resolvedMixed = try XCTUnwrap(result.effectivePorts.mixed)
    let resolvedClash = try XCTUnwrap(result.effectivePorts.clashApi)
    XCTAssertNotEqual(resolvedMixed, occupiedMixed)
    XCTAssertNotEqual(resolvedClash, occupiedClash)
    XCTAssertNotEqual(resolvedMixed, resolvedClash)

    TunnelPortResolver.writeEffectivePorts(result.effectivePorts, baseDir: tmpDir)
    XCTAssertEqual(TunnelPortResolver.readEffectivePorts(baseDir: tmpDir), result.effectivePorts)

    let data = try XCTUnwrap(result.patchedConfig.data(using: .utf8))
    let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    let inbounds = try XCTUnwrap(root["inbounds"] as? [[String: Any]])
    XCTAssertEqual(inbounds.first?["listen_port"] as? Int, resolvedMixed)
    let exp = try XCTUnwrap(root["experimental"] as? [String: Any])
    let clashApi = try XCTUnwrap(exp["clash_api"] as? [String: Any])
    XCTAssertEqual(clashApi["external_controller"] as? String, "127.0.0.1:\(resolvedClash)")
  }

  func testPortResolverReloadPreservesActivePortAndHandlesSwitch() throws {
    let tmpDir = FileManager.default.temporaryDirectory
      .appendingPathComponent("tunnel_port_reload_\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }
    let boxLog = AppBundleConfig.boxLogFileURL(base: tmpDir)
    let active = EffectivePorts(mixed: 8890, clashApi: 9090)

    // 1. 端口未改：即便外部探测认为 8890/9090 被占（即扩展自身持有），也保持原端口不自冲突
    let sameRaw = #"{"inbounds":[{"type":"mixed","tag":"mixed","listen":"127.0.0.1","listen_port":8890}],"experimental":{"clash_api":{"external_controller":"127.0.0.1:9090"}}}"#
    let sameRes = try TunnelPortResolver.resolveAndPatch(
      configContent: sameRaw,
      logFileURL: boxLog,
      lastEffective: active,
      activePorts: active,
      probe: { _ in false }
    )
    XCTAssertEqual(sameRes.effectivePorts, active)

    // 2. 用户改为空闲新端口 7890：切换到 7890，clashApi 保持 9090
    let switchFreeRaw = #"{"inbounds":[{"type":"mixed","tag":"mixed","listen":"127.0.0.1","listen_port":7890}],"experimental":{"clash_api":{"external_controller":"127.0.0.1:9090"}}}"#
    let switchFreeRes = try TunnelPortResolver.resolveAndPatch(
      configContent: switchFreeRaw,
      logFileURL: boxLog,
      lastEffective: active,
      activePorts: active,
      probe: { port in port == 7890 }
    )
    XCTAssertEqual(switchFreeRes.effectivePorts, EffectivePorts(mixed: 7890, clashApi: 9090))

    // 3. 用户改为外部已占用的 9999：安全回退至当前已持有的 active 端口 8890
    let switchBusyRaw = #"{"inbounds":[{"type":"mixed","tag":"mixed","listen":"127.0.0.1","listen_port":9999}],"experimental":{"clash_api":{"external_controller":"127.0.0.1:9090"}}}"#
    let switchBusyRes = try TunnelPortResolver.resolveAndPatch(
      configContent: switchBusyRaw,
      logFileURL: boxLog,
      lastEffective: active,
      activePorts: active,
      probe: { _ in false }
    )
    XCTAssertEqual(switchBusyRes.effectivePorts, active)
  }

  private func bindListeningSocket(address: in_addr_t) throws -> (Int32, Int) {
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    XCTAssertGreaterThanOrEqual(fd, 0)
    var reuse: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
    var addr = sockaddr_in()
    addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    addr.sin_family = sa_family_t(AF_INET)
    addr.sin_port = 0
    addr.sin_addr = in_addr(s_addr: address)
    let bindRes = withUnsafePointer(to: &addr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
      }
    }
    XCTAssertEqual(bindRes, 0)
    XCTAssertEqual(listen(fd, 1), 0)

    var boundAddr = sockaddr_in()
    var len = socklen_t(MemoryLayout<sockaddr_in>.size)
    let nameRes = withUnsafeMutablePointer(to: &boundAddr) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        getsockname(fd, $0, &len)
      }
    }
    XCTAssertEqual(nameRes, 0)
    return (fd, Int(UInt16(bigEndian: boundAddr.sin_port)))
  }
}
