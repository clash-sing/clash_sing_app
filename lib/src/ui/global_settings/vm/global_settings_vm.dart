import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/utils/user_agent_util.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'global_settings_vm.g.dart';

class GlobalSettingsState {
  GlobalSettingsState({
    required this.userAgent,
    required this.defaultUserAgent,
    required this.testUrl,
    required this.defaultTestUrl,
    required this.proxyMode,
    required this.mixedPort,
  });
  final String userAgent;
  final String defaultUserAgent;
  final String testUrl;
  final String defaultTestUrl;
  final ProxyMode proxyMode;
  final int mixedPort;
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

@riverpod
class GlobalSettingsVM extends _$GlobalSettingsVM {
  @override
  Future<GlobalSettingsState> build() async {
    return GlobalSettingsState(
      userAgent: SettingsStorage().userAgent ?? '',
      defaultUserAgent: await UserAgentUtil.getCoresInUserAgent(),
      testUrl: SettingsStorage().testUrl ?? '',
      defaultTestUrl: FlutterSingBoxConstants.defaultTestUrl,
      proxyMode: CsSettingsStorage().proxyMode,
      mixedPort: CsSettingsStorage().mixedPort,
    );
  }

  void updateUserAgent(String userAgent) {
    SettingsStorage().userAgent = userAgent;
    state = AsyncData(state.value!.copyWith(userAgent: userAgent.trim()));
  }

  void updateTestUrl(String testUrl) {
    SettingsStorage().testUrl = testUrl;
    MergeSingboxConfig.merge();
    state = AsyncData(state.value!.copyWith(testUrl: testUrl.trim()));
  }

  /// 切换代理模式: 写设置 → 更新 UI state → 重生成配置 → 若已连接则重启
  /// sing-box 让新 inbounds 生效。state 在 merge 前更新以保 UI 响应；
  /// merge / reload 串行 await，避免 reload 先于配置写完读到旧 inbounds。
  Future<void> updateProxyMode(ProxyMode mode) async {
    CsSettingsStorage().proxyMode = mode;
    state = AsyncData(state.value!.copyWith(proxyMode: mode));
    await MergeSingboxConfig.merge();
    await _maybeReload();
  }

  /// 修改 mixed 端口: 流程同模式切换。
  Future<void> updateMixedPort(int port) async {
    CsSettingsStorage().mixedPort = port;
    state = AsyncData(state.value!.copyWith(mixedPort: port));
    await MergeSingboxConfig.merge();
    await _maybeReload();
  }

  Future<void> _maybeReload() async {
    // 仅在当前已连接时重启,让新配置(inbounds)立即生效
    if (ref.read(proxyStateStreamProvider).value == ProxyState.started) {
      await ref.read(flutterSingBoxProvider).serviceReload();
    }
  }
}
