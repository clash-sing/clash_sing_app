import 'package:clash_sing_app/src/data/api/ip_api.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'home_connect_state.dart';

/// 首页 IP 信息中枢（替代原 HomeConnectVM）。
class HomeConnectCubit extends Cubit<HomeConnectState> {
  final Future<IpModel?> Function() _loader;

  HomeConnectCubit({Future<IpModel?> Function()? loader})
    : _loader = loader ?? IpApi().getIpInfo,
      super(const HomeConnectState()) {
    refresh();
  }

  Future<void> refresh() async {
    emit(state.copyWith(isLoading: true));
    try {
      final ipInfo = await _loader();
      emit(HomeConnectState(ipInfo: ipInfo, isLoading: false));
    } catch (e) {
      emit(HomeConnectState(isLoading: false, error: e.toString()));
    }
  }
}
