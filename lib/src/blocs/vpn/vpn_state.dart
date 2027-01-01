part of 'vpn_bloc.dart';

/// copyWith 哨兵，区分“未传入”与“显式传 null”。
const _unset = Object();

final class VpnState extends Equatable {
  final ProxyState proxyState;
  final ClientClashMode? clashMode;
  final List<ClientGroup>? groups;
  final ClientStatus? clientStatus;
  final Object? error;

  /// 上一次连接失败属于哪一类。和 [error] 不同，它不是一次性的：留到下一次开始连接、
  /// 连上或换订阅为止，界面靠它一直写着「连接失败」和原因。不落盘。
  ///
  /// 只有 [VpnBloc] 在两处记它：内核带着错误停下（不是用户断开途中），和 startVpn
  /// 抛错。别的命令报错只走一次性的 [error]，不算连接失败。
  final VpnErrorKind? failure;

  /// [failure] 的原文，和它一起记、一起清：归到「其它」的几种靠它写出原因和怎么办
  /// （见 `VpnErrorText.sentenceOf`）。
  final String? failureDetail;

  /// 这一次的 [error] 是不是连接失败本身（和 [error] 一样是一次性的）。提示条靠它决定
  /// 写不写「连接失败：」：[failure] 会一直留着，之后别的命令出错不该带这个前缀。
  final bool errorIsFailure;

  /// 换了订阅、改了设置以后要不要通知内核。连接中也要：Windows 上内核等着下载规则集时
  /// 写的是连接中，不通知的话它会接着用旧的配置。macOS 的隧道没连上时不接重载。
  bool get kernelActive =>
      proxyState is ProxyStarted ||
      (proxyState is ProxyStarting && defaultTargetPlatform != TargetPlatform.macOS);

  const VpnState({
    this.proxyState = const ProxyStopped(),
    this.clashMode,
    this.groups,
    this.clientStatus,
    this.error,
    this.failure,
    this.failureDetail,
    this.errorIsFailure = false,
  });

  /// error 参与 props：bloc 会丢弃与当前状态相等的新状态
  /// （bloc 9.x `if (state == _state && _emitted) return;`）。若 error 不参与
  /// 相等性，命令失败时「仅 error 变化」的状态更新会被静默丢弃，
  /// VpnErrorListener 收不到任何提示。页面侧已用 select/buildWhen 收窄，
  /// error 变化带来的偶发重建可忽略。
  @override
  List<Object?> get props => [
    proxyState,
    clashMode,
    groups,
    clientStatus,
    error,
    failure,
    failureDetail,
    errorIsFailure,
  ];

  /// 和 [other] 比，除了每秒来一次的 [clientStatus] 都一样。
  bool sameExceptClientStatus(VpnState other) =>
      copyWith(clientStatus: other.clientStatus, error: error, errorIsFailure: errorIsFailure) == other;

  /// error 刻意不设 _unset 哨兵：它是给 VpnErrorListener 的一次性字段，
  /// 不传（含仅更新其它字段的 copyWith）即清除为 null。清空保证了
  /// listenWhen 的 previous.error != current.error 在同一错误再次发生时
  /// 仍成立（相同错误可重复弹出）。勿改成哨兵保留式，否则行为回归。
  VpnState copyWith({
    ProxyState? proxyState,
    Object? clashMode = _unset,
    Object? groups = _unset,
    Object? clientStatus = _unset,
    Object? error,
    Object? failure = _unset,
    String? failureDetail,
    bool errorIsFailure = false,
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
      // 开始连接、连上：上一次失败作废。其余：传了就用传的，没传照旧留着
      failure: switch (nextProxyState) {
        ProxyStarting() || ProxyStarted() => null,
        _ =>
          identical(failure, _unset)
              ? this.failure
              : failure as VpnErrorKind?,
      },
      failureDetail: switch (nextProxyState) {
        ProxyStarting() || ProxyStarted() => null,
        _ => identical(failure, _unset) ? this.failureDetail : failureDetail,
      },
      errorIsFailure: error != null && errorIsFailure,
    );
  }
}
