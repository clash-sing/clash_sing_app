part of 'home_connect_cubit.dart';

/// 首页 IP 信息状态。
final class HomeConnectState extends Equatable {
  final IpModel? ipInfo;
  final bool isLoading;
  final String? error;

  const HomeConnectState({this.ipInfo, this.isLoading = true, this.error});

  @override
  List<Object?> get props => [ipInfo, isLoading, error];

  HomeConnectState copyWith({
    IpModel? ipInfo,
    bool? isLoading,
    String? error,
  }) {
    return HomeConnectState(
      ipInfo: ipInfo ?? this.ipInfo,
      isLoading: isLoading ?? this.isLoading,
      error: error,
    );
  }
}
