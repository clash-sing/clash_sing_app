import 'dart:async';

import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'vpn_event.dart';
part 'vpn_state.dart';

/// 内核状态中枢：持有 [FlutterSingBox]，订阅内核流并集中处理启停/模式/节点命令。
///
/// 事件驱动，内核流推送先转为内部事件再 emit 状态。
/// 实现说明：
/// - `FlutterSingBox().init()` 仍在 main() 启动链中完成（Windows 需在首帧前释放
///   内置二进制资产），本 Bloc 只标记就绪并订阅流。
/// - `connectedStatusStream` 在 Windows 平台未实现，订阅走容错路径。
class VpnBloc extends Bloc<VpnEvent, VpnState> {
  final FlutterSingBox _singBox;

  bool _initialized = false;

  /// 当前这一轮连接是否曾进入过 [ProxyStarted]。
  /// 用于区分「已连上后断开途中报错」与「启动阶段未经连接直接经过 ProxyStopping 失败」（如 macOS）。
  bool _wasConnected = false;

  /// 用户在「连接中」时要求停止（取消这一次连接）的时刻；被打断的那一次启动有了回音就清掉，
  /// Windows 上重新连接时也清掉（见 [_onStart]）。
  ///
  /// 被打断的启动随后会自己给一次结果：通常是报错（内核进程是被停掉的，启动的一方看到的是
  /// 「启动失败」），那不是连接失败，不记、不提示；也可能停止的请求没有赶上、内核还是起来了，
  /// 那时补发一次停止。回音只有一次；一直等不到的话过了 [_echoWindow] 就不再等，免得把之后
  /// 不相干的一次失败或一次连上算到它头上。
  DateTime? _cancelledAt;

  /// 取消以后用户有没有又发起一次连接。发起过、还在等回音时：回音里的报错仍然不算，但「连上了」
  /// 是用户要的，不补停止。
  bool _restartedAfterCancel = false;

  /// 等回音的时限。回音通常在停止后一秒内到；这里只是给「一直等不到」封个顶。
  static const _echoWindow = Duration(seconds: 30);

  final DateTime Function() _clock;

  /// 连接前问一次：连上也不能上网时返回原因，不去连。
  final Future<String?> Function()? _whyNotStart;

  bool get _echoPending {
    final at = _cancelledAt;
    if (at == null) return false;
    if (_clock().difference(at) <= _echoWindow) return true;
    _cancelledAt = null;
    return false;
  }
  StreamSubscription<ProxyState>? _proxyStateSub;
  StreamSubscription<ClientClashMode>? _clashModeSub;
  StreamSubscription<List<ClientGroup>>? _groupSub;
  StreamSubscription<ClientStatus>? _clientStatusSub;

  /// 这次连接收到过分组没有。内核重启可以不经过「已停止」，[VpnState.groups] 里留着的是上一次
  /// 连接的：新连接的第一份内容相同也要送出去，别处靠它知道分组已经是这次连接的。
  bool _groupsAreCurrent = false;

  /// 要不要接收流量状态（见 [VpnTrafficWatchChanged]）。
  bool _watchTraffic = true;

  VpnBloc({FlutterSingBox? singBox, DateTime Function()? clock, this._whyNotStart})
    : _singBox = singBox ?? sl<FlutterSingBox>(),
      _clock = clock ?? DateTime.now,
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
    on<VpnTrafficWatchChanged>(_onTrafficWatchChanged);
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
    if (_watchTraffic) _subscribeTraffic();
  }

  /// [skipFirst]：内核对新的监听先发一条网速为 0 的状态，下一秒才是真实网速。
  void _subscribeTraffic({bool skipFirst = false}) {
    _clientStatusSub = _subscribeSafely(
      () => skipFirst ? _singBox.connectedStatusStream.skip(1) : _singBox.connectedStatusStream,
      (status) => add(_VpnClientStatusUpdated(status)),
      'connectedStatusStream',
    );
  }

  void _onTrafficWatchChanged(VpnTrafficWatchChanged event, Emitter<VpnState> emit) {
    if (event.watching == _watchTraffic) return;
    _watchTraffic = event.watching;
    if (!_initialized) return;
    if (_watchTraffic) {
      // 连着时跳过那条 0，否则每次回到 App 网速都先变成 0
      _subscribeTraffic(skipFirst: state.proxyState is ProxyStarted);
    } else {
      _clientStatusSub?.cancel();
      _clientStatusSub = null;
    }
  }

  Future<void> _onStart(VpnStartRequested event, Emitter<VpnState> emit) {
    if (_cancelledAt != null) _restartedAfterCancel = true;
    return _run(() async {
      if (await _whyNotStart?.call() case final String reason) throw Exception(reason);
      // Windows 插件一开始启动就作废上一次，上一次的启动结果不再写状态：之后的报错和连上都是这一次的。
      // 不能在收到不带错误的「已停止」时就清：没有重新连接时，被打断的那一次的报错可以在它之后才到
      if (defaultTargetPlatform == TargetPlatform.windows) _cancelledAt = null;
      await _singBox.startVpn();
    }, 'startVpn', fromStart: true);
  }

  Future<void> _onStop(VpnStopRequested event, Emitter<VpnState> emit) {
    // 安卓的服务被打断时不报错，也不会再连上：没有回音要等
    if (state.proxyState is ProxyStarting && defaultTargetPlatform != TargetPlatform.android) {
      _cancelledAt = _clock();
      _restartedAfterCancel = false;
    }
    return _run(() => _singBox.stopVpn(), 'stopVpn');
  }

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
    if (status is! ProxyStarted) _groupsAreCurrent = false;
    final stoppingFromConnected = state.proxyState is ProxyStopping && _wasConnected;
    if (status is ProxyStarted) {
      _wasConnected = true;
    } else if (status is ProxyStarting || status is ProxyStopped) {
      _wasConnected = false;
    }
    if (_echoPending) {
      if (status is ProxyStarted) {
        _cancelledAt = null;
        if (!_restartedAfterCancel) {
          // 停止的请求没有赶上：照用户的意思再停一次
          emit(state.copyWith(proxyState: status));
          add(const VpnStopRequested());
          return;
        }
      } else if (status is ProxyStopped && status.errMessage?.isNotEmpty == true) {
        _cancelledAt = null;
        AppLogger.i('VpnBloc 连接已取消，忽略被打断的启动报的错：${status.errMessage}');
        // 用户已经又发起了一次连接：这条是上一次的，状态不跟着它退回「已停止」
        if (!_restartedAfterCancel) emit(state.copyWith(proxyState: status));
        return;
      }
    }
    if (status is ProxyStopped && status.errMessage?.isNotEmpty == true) {
      // 保留原始错误文案，避免 UI 展示时多出 "Exception: " 前缀
      // 仅「已连上后的断开途中带错停下」算断开出错（只弹提示，不记 failure）；
      // 从连接中未经已连接直接经过 ProxyStopping 停下（如 macOS 启动失败）仍算连接失败。
      emit(
        stoppingFromConnected
            ? state.copyWith(proxyState: status, error: status.errMessage)
            : state.copyWith(
              proxyState: status,
              error: status.errMessage,
              failure: VpnErrorText.kindOf(status.errMessage!),
              failureDetail: status.errMessage,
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
    // Windows 上插件每秒拉一次分组，内容多半没变：当成变化的话，界面每秒都要重画一次
    if (_groupsAreCurrent && _sameGroups(state.groups, event.groups)) return;
    _groupsAreCurrent = state.proxyState is ProxyStarted;
    emit(state.copyWith(groups: event.groups));
  }

  /// 插件的分组和条目没有按内容比较的 `==`，逐项比。
  static bool _sameGroups(List<ClientGroup>? a, List<ClientGroup> b) {
    if (a == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final (x, y) = (a[i], b[i]);
      if (x.tag != y.tag ||
          x.type != y.type ||
          x.selectable != y.selectable ||
          x.selected != y.selected ||
          x.isExpand != y.isExpand) {
        return false;
      }
      final (xs, ys) = (x.items ?? const <ClientGroupItem>[], y.items ?? const <ClientGroupItem>[]);
      if (xs.length != ys.length) return false;
      for (var j = 0; j < xs.length; j++) {
        if (xs[j].tag != ys[j].tag ||
            xs[j].type != ys[j].type ||
            xs[j].urlTestTime != ys[j].urlTestTime ||
            xs[j].urlTestDelay != ys[j].urlTestDelay) {
          return false;
        }
      }
    }
    return true;
  }

  void _onClientStatusUpdated(
    _VpnClientStatusUpdated event,
    Emitter<VpnState> emit,
  ) {
    // 内核用累计流量的差算网速。重载配置后累计流量从 0 重新开始，那一秒的差是负数：按 0 显示
    final status = event.status;
    if (status.uplink < 0) status.uplink = 0;
    if (status.downlink < 0) status.downlink = 0;
    emit(state.copyWith(clientStatus: status));
  }

  void _onError(_VpnErrorOccurred event, Emitter<VpnState> emit) {
    // startVpn 抛错（例如没给 VPN 权限）时内核流不会再推送什么，这里记下连接失败。
    // 没停着的时候不记：已经连着或正在连，状态流自己会给结果。
    // 用户取消了这一次连接：启动抛的错不算失败，也不提示
    if (event.fromStart && _echoPending && !_restartedAfterCancel) return;
    if (event.fromStart && state.proxyState is ProxyStopped) {
      emit(
        state.copyWith(
          error: event.error,
          failure: VpnErrorText.kindOf('${event.error}'),
          failureDetail: '${event.error}',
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
