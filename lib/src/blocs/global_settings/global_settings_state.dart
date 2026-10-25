part of 'global_settings_cubit.dart';

/// 全局设置状态（同步可读字段；默认 User-Agent 异步补全）。
final class GlobalSettingsState extends Equatable {
  final String userAgent;
  final String defaultUserAgent;
  final String testUrl;
  final String defaultTestUrl;
  final ProxyMode proxyMode;
  final int mixedPort;

  const GlobalSettingsState({
    required this.userAgent,
    required this.defaultUserAgent,
    required this.testUrl,
    required this.defaultTestUrl,
    required this.proxyMode,
    required this.mixedPort,
  });

  @override
  List<Object?> get props => [
    userAgent,
    defaultUserAgent,
    testUrl,
    defaultTestUrl,
    proxyMode,
    mixedPort,
  ];

  GlobalSettingsState copyWith({
    String? userAgent,
    String? defaultUserAgent,
    String? testUrl,
    String? defaultTestUrl,
    ProxyMode? proxyMode,
    int? mixedPort,
  }) {
    return GlobalSettingsState(
      userAgent: userAgent ?? this.userAgent,
      defaultUserAgent: defaultUserAgent ?? this.defaultUserAgent,
      testUrl: testUrl ?? this.testUrl,
      defaultTestUrl: defaultTestUrl ?? this.defaultTestUrl,
      proxyMode: proxyMode ?? this.proxyMode,
      mixedPort: mixedPort ?? this.mixedPort,
    );
  }
}
