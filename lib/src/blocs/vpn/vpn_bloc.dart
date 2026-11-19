import 'dart:async';

import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'vpn_event.dart';
part 'vpn_state.dart';

/// 内核状态中枢：持有 [FlutterSingBox]，订阅内核流并集中处理启停/模式/节点命令。
///
/// 与 fff_vpn 的 VpnBloc 对齐：事件驱动，内核流推送先转为内部事件再 emit 状态。
/// 与 fff_vpn 的差异：
/// - `FlutterSingBox().init()` 仍在 main() 启动链中完成（Windows 需在首帧前释放
///   内置二进制资产），本 Bloc 只标记就绪并订阅流。
/// - `connectedStatusStream` 在 Windows 平台未实现，订阅走容错路径。
class VpnBloc extends Bloc<VpnEvent, VpnState> {
  final FlutterSingBox _singBox;

  bool _initialized = false;
  StreamSubscription<ProxyState>? _proxyStateSub;
  StreamSubscription<ClientClashMode>? _clashModeSub;
  StreamSubscription<List<ClientGroup>>? _groupSub;
  StreamSubscription<ClientStatus>? _clientStatusSub;

  VpnBloc({FlutterSingBox? singBox})
    : _singBox = singBox ?? sl<FlutterSingBox>(),
      super(const VpnState()) {
    on<VpnInitRequested>(_onInit);
    on<VpnStartRequested>(_onStart);
    on<VpnStopRequested>(_onStop);
    on<VpnClashModeChanged>(_onSetClashMode);
    on<VpnOutboundChanged>(_onSetOutbound);
    on<VpnUrlTest>(_onUrlTest);
    on<VpnReloadRequested>(_onReload);
    on<VpnGroupExpandChanged>(_onSetGroupExpand);
    on<_VpnProxyStateUpdated>(_onProxyStateUpdated);
    on<_VpnClashModeUpdated>(_onClashModeUpdated);
    on<_VpnGroupUpdated>(_onGroupUpdated);
    on<_VpnClientStatusUpdated>(_onClientStatusUpdated);
    on<_VpnErrorOccurred>(_onError);
    on<VpnFailureCleared>(_onFailureCleared);
  }

  Future<void> _onInit(VpnInitRequested event, Emitter<VpnState> emit) async {
    await _cancelSubscriptions();
    _initialized = true;

    _proxyStateSub = _subscribeSafely(
      () => _singBox.proxyStateStream,
      (status) => add(_VpnProxyStateUpdated(status)),
      'proxyStateStream',
    );
    _clashModeSub = _subscribeSafely(
      () => _singBox.clashModeStream,
      (mode) => add(_VpnClashModeUpdated(mode)),
      'clashModeStream',
    );
    _groupSub = _subscribeSafely(
      () => _singBox.groupStream,
      (groups) => add(_VpnGroupUpdated(groups)),
      'groupStream',
    );
    _clientStatusSub = _subscribeSafely(
      () => _singBox.connectedStatusStream,
      (status) => add(_VpnClientStatusUpdated(status)),
      'connectedStatusStream',
    );
  }

  Future<void> _onStart(VpnStartRequested event, Emitter<VpnState> emit) =>
      _run(() => _singBox.startVpn(), 'startVpn', fromStart: true);

  Future<void> _onStop(VpnStopRequested event, Emitter<VpnState> emit) =>
      _run(() => _singBox.stopVpn(), 'stopVpn');

  Future<void> _onSetClashMode(
    VpnClashModeChanged event,
    Emitter<VpnState> emit,
  ) => _run(() => _singBox.setClashMode(event.mode), 'setClashMode');

  Future<void> _onSetOutbound(
    VpnOutboundChanged event,
    Emitter<VpnState> emit,
  ) => _run(
    () => _singBox.selectOutbound(
      groupTag: event.group,
      outboundTag: event.outbound,
    ),
    'selectOutbound',
  );

  Future<void> _onUrlTest(VpnUrlTest event, Emitter<VpnState> emit) =>
      _run(() => _singBox.urlTest(groupTag: event.group), 'urlTest');

  Future<void> _onReload(VpnReloadRequested event, Emitter<VpnState> emit) =>
      _run(() => _singBox.serviceReload(), 'serviceReload');

  Future<void> _onSetGroupExpand(
    VpnGroupExpandChanged event,
    Emitter<VpnState> emit,
  ) => _run(
    () => _singBox.setGroupExpand(
      groupTag: event.group,
      isExpand: event.isExpand,
    ),
    'setGroupExpand',
  );

  void _onProxyStateUpdated(
    _VpnProxyStateUpdated event,
    Emitter<VpnState> emit,
  ) {
    final status = event.status;
    if (status is ProxyStopped && status.errMessage?.isNotEmpty == true) {
      // 保留原始错误文案，避免 UI 展示时多出 "Exception: " 前缀
      // 断开途中带错停下是「断开出错」，不是连接失败：只弹提示，不记 failure
      final stopping = state.proxyState is ProxyStopping;
      emit(
        stopping
            ? state.copyWith(proxyState: status, error: status.errMessage)
            : state.copyWith(
              proxyState: status,
              error: status.errMessage,
              failure: VpnErrorText.kindOf(status.errMessage!),
              errorIsFailure: true,
            ),
      );
    } else {
      emit(state.copyWith(proxyState: status));
    }
  }

  void _onClashModeUpdated(_VpnClashModeUpdated event, Emitter<VpnState> emit) {
    emit(state.copyWith(clashMode: event.mode));
  }

  void _onGroupUpdated(_VpnGroupUpdated event, Emitter<VpnState> emit) {
    emit(state.copyWith(groups: event.groups));
  }

  void _onClientStatusUpdated(
    _VpnClientStatusUpdated event,
    Emitter<VpnState> emit,
  ) {
    emit(state.copyWith(clientStatus: event.status));
  }

  void _onError(_VpnErrorOccurred event, Emitter<VpnState> emit) {
    // startVpn 抛错（例如没给 VPN 权限）时内核流不会再推送什么，这里记下连接失败。
    // 没停着的时候不记：已经连着或正在连，状态流自己会给结果。
    if (event.fromStart && state.proxyState is ProxyStopped) {
      emit(
        state.copyWith(
          error: event.error,
          failure: VpnErrorText.kindOf('${event.error}'),
          errorIsFailure: true,
        ),
      );
    } else {
      emit(state.copyWith(error: event.error));
    }
  }

  void _onFailureCleared(VpnFailureCleared event, Emitter<VpnState> emit) {
    if (state.failure == null) return;
    // error 照 copyWith 的约定一起清掉：它本来就是一次性的
    emit(state.copyWith(failure: null));
  }

  /// 统一执行：守卫初始化状态 + 捕获错误。
  Future<void> _run(
    Future<void> Function() action,
    String label, {
    bool fromStart = false,
  }) async {
    if (!_initialized) {
      AppLogger.e('VpnBloc $label 失败：未初始化');
      add(_VpnErrorOccurred(StateError('VpnBloc 未初始化')));
      return;
    }
    try {
      await action();
    } catch (error, stackTrace) {
      AppLogger.e(
        'VpnBloc $label 异常：$error',
        error: error,
        stackTrace: stackTrace,
      );
      add(_VpnErrorOccurred(error, fromStart: fromStart));
    }
  }

  /// 容错订阅：同步异常（如 Windows 未实现 connectedStatusStream）与流内错误
  /// 只记日志，不阻断其它内核流的订阅。
  StreamSubscription<T>? _subscribeSafely<T>(
    Stream<T> Function() streamFactory,
    void Function(T value) onData,
    String label,
  ) {
    try {
      return streamFactory().listen(
        onData,
        onError: (Object error, StackTrace stackTrace) {
          AppLogger.w(
            'VpnBloc $label 流错误：$error',
            error: error,
            stackTrace: stackTrace,
          );
        },
        cancelOnError: false,
      );
    } catch (error, stackTrace) {
      AppLogger.w(
        'VpnBloc $label 不可用：$error',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<void> _cancelSubscriptions() async {
    await _proxyStateSub?.cancel();
    await _clashModeSub?.cancel();
    await _groupSub?.cancel();
    await _clientStatusSub?.cancel();
    _proxyStateSub = null;
    _clashModeSub = null;
    _groupSub = null;
    _clientStatusSub = null;
  }

  @override
  Future<void> close() async {
    await _cancelSubscriptions();
    return super.close();
  }
}
