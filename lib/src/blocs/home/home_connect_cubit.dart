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

  /// 请求代次：重试后用于丢弃旧请求的迟到结果。
  int _generation = 0;

  HomeConnectCubit({
    Future<IpModel?> Function()? loader,
    this.timeout = const Duration(seconds: 15),
  }) : _loader = loader ?? IpApi().getIpInfo,
       super(const HomeConnectState()) {
    refresh();
  }

  Future<void> refresh() async {
    final generation = ++_generation;
    emit(state.copyWith(isLoading: true));
    try {
      final ipInfo = await _loader().timeout(timeout);
      if (isClosed || generation != _generation) return;
      emit(HomeConnectState(ipInfo: ipInfo, isLoading: false));
    } catch (e) {
      if (isClosed || generation != _generation) return;
      emit(HomeConnectState(isLoading: false, error: e.toString()));
    }
  }
}
