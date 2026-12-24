part of 'vpn_bloc.dart';

sealed class VpnEvent {
  const VpnEvent();
}

/// 初始化引擎状态：标记就绪并订阅内核流。
final class VpnInitRequested extends VpnEvent {
  const VpnInitRequested();
}

/// 启动 VPN。
final class VpnStartRequested extends VpnEvent {
  const VpnStartRequested();
}

/// 停止 VPN。
final class VpnStopRequested extends VpnEvent {
  const VpnStopRequested();
}

/// 设置 Clash 模式。
final class VpnClashModeChanged extends VpnEvent {
  final String mode;
  const VpnClashModeChanged(this.mode);
}

/// 切换指定组的 outbound。
final class VpnOutboundChanged extends VpnEvent {
  final String group;
  final String outbound;
  const VpnOutboundChanged({required this.group, required this.outbound});
}

/// 测试代理组延迟。
final class VpnUrlTest extends VpnEvent {
  final String group;
  const VpnUrlTest(this.group);
}

/// 重载内核配置。
final class VpnReloadRequested extends VpnEvent {
  const VpnReloadRequested();
}

/// 设置组展开状态。
final class VpnGroupExpandChanged extends VpnEvent {
  final String group;
  final bool isExpand;
  const VpnGroupExpandChanged({required this.group, required this.isExpand});
}

/// 清掉上一次连接失败的记录（[VpnState.failure]）：换订阅、删订阅时发，
/// 上一个订阅的失败原因不该留在新订阅的主页上。
final class VpnFailureCleared extends VpnEvent {
  const VpnFailureCleared();
}

/// 要不要接着收流量状态（[VpnState.clientStatus]）。内核每秒推送一次，界面看不见时停掉省电。
final class VpnTrafficWatchChanged extends VpnEvent {
  final bool watching;
  const VpnTrafficWatchChanged(this.watching);
}

/// 内部事件：proxyState 流推送。
final class _VpnProxyStateUpdated extends VpnEvent {
  final ProxyState status;
  const _VpnProxyStateUpdated(this.status);
}

/// 内部事件：clashMode 流推送。
final class _VpnClashModeUpdated extends VpnEvent {
  final ClientClashMode mode;
  const _VpnClashModeUpdated(this.mode);
}

/// 内部事件：group 流推送。
final class _VpnGroupUpdated extends VpnEvent {
  final List<ClientGroup> groups;
  const _VpnGroupUpdated(this.groups);
}

/// 内部事件：connectedStatus 流推送。
final class _VpnClientStatusUpdated extends VpnEvent {
  final ClientStatus status;
  const _VpnClientStatusUpdated(this.status);
}

/// 内部事件：操作异常。
final class _VpnErrorOccurred extends VpnEvent {
  final Object error;

  /// 这个异常来自 startVpn：是一次连接失败，要记进 [VpnState.failure]。
  final bool fromStart;
  const _VpnErrorOccurred(this.error, {this.fromStart = false});
}
