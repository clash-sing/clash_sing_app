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

/// 分应用代理状态：应用列表、模式、选中集合与图标缓存。
final class SplitTunnelingState extends Equatable {
  final List<AppPackageModel> appList;
  final SplitTunnelingMode mode;
  final Set<String> selectedPackages;

  /// 包名 → 图标字节（null 表示已请求但无图标）
  final Map<String, Uint8List?> icons;
  final bool isLoading;
  final String? error;

  const SplitTunnelingState({
    required this.appList,
    this.mode = SplitTunnelingMode.off,
    this.selectedPackages = const {},
    this.icons = const {},
    this.isLoading = true,
    this.error,
  });

  @override
  List<Object?> get props => [
    appList,
    mode,
    selectedPackages,
    icons,
    isLoading,
    error,
  ];

  SplitTunnelingState copyWith({
    List<AppPackageModel>? appList,
    SplitTunnelingMode? mode,
    Set<String>? selectedPackages,
    Map<String, Uint8List?>? icons,
    bool? isLoading,
    String? error,
  }) {
    return SplitTunnelingState(
      appList: appList ?? this.appList,
      mode: mode ?? this.mode,
      selectedPackages: selectedPackages ?? this.selectedPackages,
      icons: icons ?? this.icons,
      isLoading: isLoading ?? this.isLoading,
      error: error ?? this.error,
    );
  }
}
