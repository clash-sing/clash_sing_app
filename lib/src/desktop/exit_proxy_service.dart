import 'dart:io' as io;

import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

import 'package:clash_sing_app/src/storage/settings_storage.dart';

/// 退出时停止代理所需内核操作的抽象接口，便于注入单测（同 AutoStartApplier 思路）。
abstract class ExitProxyApplier {
  /// 读取当前内核代理状态（取缓存的最近状态）。
  Future<ProxyState> currentState();

  /// 停止代理（与页面手动关闭代理同一路径，含把系统代理写回打开前的设置）。
  Future<void> stop();
}

/// 退出程序时按代理状态与「保持代理开启」设置决定是否停止代理（Windows 与 macOS 生效）。
///
/// - 设置关闭（默认）：代理在运行（started/starting）则停止，
///   与页面手动关闭走同一路径（Windows helper `/stop` / macOS `stopVPNTunnel`）。
/// - 设置开启：代理在运行（started/starting）则保持现状，由后台服务或系统 PacketTunnel 继续托管运行。
/// - Windows 正在停止（stopping）时不看设置，都走一遍停止：内核会停掉，没有可保持的代理；
///   等内核停完、系统代理写回后再退出，否则系统代理留在已停掉的端口上。macOS 的隧道由系统停完，不等。
/// - 其他平台（Linux/移动端）无此语义：直接跳过，不查状态、不停止。
/// - best-effort：任何异常仅 debugPrint，不抛出、不阻断退出流程。
///
/// 单例通过 [instance] 访问；测试用构造函数注入
/// [isWindows] / [isMacOS] / [keepProxyOnExit] / [applier]。
class ExitProxyService {
  ExitProxyService({
    bool Function()? isWindows,
    bool Function()? isMacOS,
    bool Function()? keepProxyOnExit,
    ExitProxyApplier? applier,
  })  : _isWindows = isWindows ?? _defaultIsWindows,
        _isMacOS = isMacOS ?? _defaultIsMacOS,
        _keepProxyOnExit = keepProxyOnExit ?? _defaultKeepProxyOnExit,
        _injectedApplier = applier;

  static bool _defaultIsWindows() => io.Platform.isWindows;
  static bool _defaultIsMacOS() => io.Platform.isMacOS;
  static bool _defaultKeepProxyOnExit() => SettingsStorage().keepProxyOnExit;

  /// 单例：使用真实平台判定、真实设置与真实内核 applier。
  static final ExitProxyService instance = ExitProxyService();

  final bool Function() _isWindows;
  final bool Function() _isMacOS;
  final bool Function() _keepProxyOnExit;
  final ExitProxyApplier? _injectedApplier;

  ExitProxyApplier get _applier => _injectedApplier ?? _SingBoxExitProxyApplier();

  /// 退出前调用：按状态与设置停止代理（见类注释的判定规则）。
  Future<void> stopIfConfigured() async {
    if (!_isWindows() && !_isMacOS()) return;
    // 只读一次：以退出开始时的设置为准
    final keepProxyOnExit = _keepProxyOnExit();
    // Windows 先查状态：正在停止时不看这个设置
    if (!_isWindows() && keepProxyOnExit) {
      debugPrint('ExitProxyService: keepProxyOnExit=true，保持代理运行');
      return;
    }
    try {
      final state = await _applier.currentState();
      final shouldStop = switch (state) {
        // 已经在停止：内核会停掉，没有可保持的代理
        ProxyStopping() => _isWindows(),
        ProxyStarted() || ProxyStarting() => !keepProxyOnExit,
        _ => false,
      };
      if (!shouldStop) {
        debugPrint('ExitProxyService: 不停止代理 (state=$state)');
        return;
      }
      debugPrint('ExitProxyService: 正在停止代理 (state=$state)');
      await _applier.stop();
      debugPrint('ExitProxyService: 代理已停止');
    } catch (e) {
      // 停止失败不应阻断退出：仅记日志，交由下次启动的崩溃自愈兜底。
      debugPrint('退出时停止代理失败: $e');
    }
  }
}

/// 真实实现：直接调用 flutter_sing_box 插件。
class _SingBoxExitProxyApplier implements ExitProxyApplier {
  @override
  Future<ProxyState> currentState() {
    // Windows 与 macOS 的 proxyStateStream 首个事件即缓存的最近状态。
    return FlutterSingBox().proxyStateStream.first;
  }

  @override
  Future<void> stop() async {
    // macOS stopVPNTunnel 为异步 XPC 调用，需等待状态回落至 ProxyStopped（最多 3 秒），
    // 防止宿主进程先退出导致停止指令尚未完成交接。
    final Future<ProxyState>? waitStopped = io.Platform.isMacOS
        ? FlutterSingBox()
            .proxyStateStream
            .firstWhere((s) => s is ProxyStopped)
            .timeout(
              const Duration(seconds: 3),
              onTimeout: () => const ProxyStopped(),
            )
        : null;
    await FlutterSingBox().stopVpn();
    if (waitStopped != null) {
      await waitStopped;
    }
  }
}
