import 'dart:async';

import 'package:clash_sing_app/src/data/api/ip_api.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'home_connect_state.dart';

/// 首页 IP 信息中枢（替代原 HomeConnectVM）。
class HomeConnectCubit extends Cubit<HomeConnectState> {
  final Future<IpModel?> Function() _loader;

  /// 整体兜底超时：即使 [_loader] 永不返回，界面也要在有限时间内退出
  /// 加载态（IpApi 内部已按单请求设超时，这里再保一层底）。
  final Duration timeout;

  /// 取不到以后隔多久自己再试。断网时连接、或刚连上网络还没通，第一次多半取不到；
  /// 网络恢复以后不该要人手动点刷新。只试这几次，之后停下，留着「未取到」：
  /// 没有网络状态的通知可用，不做无限轮询。
  final List<Duration> retryDelays;

  static const List<Duration> defaultRetryDelays = [
    Duration(seconds: 5),
    Duration(seconds: 15),
    Duration(seconds: 45),
  ];

  /// 请求代次：重试后用于丢弃旧请求的迟到结果。
  int _generation = 0;

  /// 排着的下一次获取：自动重试，或 [refresh] 的等待。
  Timer? _retryTimer;

  HomeConnectCubit({
    Future<IpModel?> Function()? loader,
    this.timeout = const Duration(seconds: 15),
    this.retryDelays = defaultRetryDelays,
  }) : _loader = loader ?? IpApi().getIpInfo,
       super(const HomeConnectState()) {
    refresh();
  }

  /// 人点刷新、或连接状态变了时调用。之前排着的自动重试作废，失败的话按这一次重新排。
  ///
  /// [settle] 大于零时先等这么久再取，期间写「加载中」；等待中又调用一次就重新等。出口可能
  /// 接连换几次的时候用：只在停下以后取一次，不对查询站点连发请求。
  Future<void> refresh({Duration settle = Duration.zero}) async {
    _retryTimer?.cancel();
    final generation = ++_generation;
    emit(state.copyWith(isLoading: true));
    if (settle > Duration.zero) {
      _retryTimer = Timer(settle, () => _load(generation, attempt: 0));
      return;
    }
    await _load(generation, attempt: 0);
  }

  /// 取一次。[attempt] 是第几次自动重试（0 是 [refresh] 触发的那一次）。
  /// 自动重试不先写「加载中」：界面保持「未取到」，取到了才换。
  Future<void> _load(int generation, {required int attempt}) async {
    try {
      final ipInfo = await _loader().timeout(timeout);
      if (isClosed || generation != _generation) return;
      emit(HomeConnectState(ipInfo: ipInfo, isLoading: false));
    } catch (e) {
      if (isClosed || generation != _generation) return;
      emit(HomeConnectState(isLoading: false, error: e.toString()));
      if (attempt < retryDelays.length) {
        _retryTimer = Timer(retryDelays[attempt], () {
          if (isClosed || generation != _generation) return;
          _load(generation, attempt: attempt + 1);
        });
      }
    }
  }

  @override
  Future<void> close() {
    _retryTimer?.cancel();
    return super.close();
  }
}
