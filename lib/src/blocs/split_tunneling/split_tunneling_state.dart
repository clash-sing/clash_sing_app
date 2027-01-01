part of 'split_tunneling_cubit.dart';

/// 分应用代理模式
enum SplitTunnelingMode {
  off(0),
  whitelist(1),
  blacklist(2);

  const SplitTunnelingMode(this.value);
  final int value;

  static SplitTunnelingMode fromValue(int value) {
    return SplitTunnelingMode.values.firstWhere((element) => element.value == value);
  }
}

/// 分应用代理状态：应用列表、模式、选中集合。
final class SplitTunnelingState extends Equatable {
  final List<AppPackageModel> appList;
  final SplitTunnelingMode mode;
  final Set<String> selectedPackages;
  final bool isLoading;

  /// 应用列表读不到。
  final bool failed;

  const SplitTunnelingState({
    required this.appList,
    this.mode = SplitTunnelingMode.off,
    this.selectedPackages = const {},
    this.isLoading = true,
    this.failed = false,
  });

  @override
  List<Object?> get props => [
    appList,
    mode,
    selectedPackages,
    isLoading,
    failed,
  ];

  SplitTunnelingState copyWith({
    List<AppPackageModel>? appList,
    SplitTunnelingMode? mode,
    Set<String>? selectedPackages,
    bool? isLoading,
    bool? failed,
  }) {
    return SplitTunnelingState(
      appList: appList ?? this.appList,
      mode: mode ?? this.mode,
      selectedPackages: selectedPackages ?? this.selectedPackages,
      isLoading: isLoading ?? this.isLoading,
      failed: failed ?? this.failed,
    );
  }
}
