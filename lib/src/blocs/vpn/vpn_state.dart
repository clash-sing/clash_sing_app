part of 'vpn_bloc.dart';

/// copyWith 哨兵，区分“未传入”与“显式传 null”。
const _unset = Object();

final class VpnState {
  final ProxyState proxyState;
  final ClientClashMode? clashMode;
  final List<ClientGroup>? groups;
  final ClientStatus? clientStatus;
  final Object? error;

  const VpnState({
    this.proxyState = const ProxyStopped(),
    this.clashMode,
    this.groups,
    this.clientStatus,
    this.error,
  });

  VpnState copyWith({
    ProxyState? proxyState,
    Object? clashMode = _unset,
    Object? groups = _unset,
    Object? clientStatus = _unset,
    Object? error,
  }) {
    final nextProxyState = proxyState ?? this.proxyState;
    if (nextProxyState is ProxyStopped) {
      // 停止后清空上一个会话的组/模式信息，避免 UI 残留
      clashMode = null;
      groups = null;
    }
    return VpnState(
      proxyState: nextProxyState,
      clashMode: identical(clashMode, _unset)
          ? this.clashMode
          : clashMode as ClientClashMode?,
      groups: identical(groups, _unset)
          ? this.groups
          : groups as List<ClientGroup>?,
      clientStatus: identical(clientStatus, _unset)
          ? this.clientStatus
          : clientStatus as ClientStatus?,
      error: error,
    );
  }
}
