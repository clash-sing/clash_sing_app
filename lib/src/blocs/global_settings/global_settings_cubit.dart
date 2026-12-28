import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'global_settings_state.dart';

/// 全局设置中枢（用户代理 / 测试 URL / 代理模式 / mixed 端口）。
///
/// 构造时同步读取全部持久化设置，默认 User-Agent 由 [defaultUserAgentLoader]
/// 异步补全（不影响其他字段的可用性，也没有 AsyncValue loading 态）。
class GlobalSettingsCubit extends Cubit<GlobalSettingsState> {
  final VpnBloc _vpnBloc;
  final Future<String> Function() _defaultUserAgentLoader;

  GlobalSettingsCubit({
    VpnBloc? vpnBloc,
    Future<String> Function()? defaultUserAgentLoader,
  }) : _vpnBloc = vpnBloc ?? sl<VpnBloc>(),
       _defaultUserAgentLoader =
           defaultUserAgentLoader ?? SubscribeUserAgent.getCoresInUserAgent,
       super(
         GlobalSettingsState(
           userAgent: SettingsStorage().userAgent ?? '',
           defaultUserAgent: '',
           testUrl: SettingsStorage().testUrl ?? '',
           defaultTestUrl: FlutterSingBoxConstants.defaultTestUrl,
           proxyMode: CsSettingsStorage().proxyMode,
           mixedPort: CsSettingsStorage().mixedPort,
         ),
       ) {
    _loadDefaultUserAgent();
  }

  Future<void> _loadDefaultUserAgent() async {
    try {
      final ua = await _defaultUserAgentLoader();
      emit(state.copyWith(defaultUserAgent: ua));
    } catch (_) {
      // 默认 UA 仅用于展示占位，失败不影响设置读写
    }
  }

  void updateUserAgent(String userAgent) {
    SettingsStorage().userAgent = userAgent;
    emit(state.copyWith(userAgent: userAgent.trim()));
  }

  /// 测试 URL 整理成要存的样子：空着是用默认值；不是 http、https 的网址时返回 null（内核测不了）。
  static String? normalizeTestUrl(String text) {
    final url = text.trim();
    if (url.isEmpty) return url;
    final uri = url.contains(RegExp(r'\s')) ? null : Uri.tryParse(url);
    return uri != null && (uri.isScheme('http') || uri.isScheme('https')) && uri.host.isNotEmpty ? url : null;
  }

  /// 修改测试 URL：流程同模式切换（测速用的网址写在配置里）。
  Future<void> updateTestUrl(String testUrl) async {
    SettingsStorage().testUrl = testUrl;
    emit(state.copyWith(testUrl: testUrl.trim()));
    await MergeSingboxConfig.merge();
    _maybeReload();
  }

  /// 切换代理模式：写设置 → 更新 state → 重生成配置 → 已连接则重载内核。
  Future<void> updateProxyMode(ProxyMode mode) async {
    CsSettingsStorage().proxyMode = mode;
    emit(state.copyWith(proxyMode: mode));
    await MergeSingboxConfig.merge();
    _maybeReload();
  }

  /// 修改 mixed 端口：流程同模式切换。
  Future<void> updateMixedPort(int port) async {
    CsSettingsStorage().mixedPort = port;
    emit(state.copyWith(mixedPort: port));
    await MergeSingboxConfig.merge();
    _maybeReload();
  }

  void _maybeReload() {
    // 仅在当前已连接时重载，让新配置（inbounds）立即生效
    if (_vpnBloc.state.proxyState is ProxyStarted) {
      _vpnBloc.add(const VpnReloadRequested());
    }
  }
}
