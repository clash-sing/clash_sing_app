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
  });
  final String userAgent;
  final String defaultUserAgent;
  final String testUrl;
  final String defaultTestUrl;
  GlobalSettingsState copyWith({
    String? userAgent,
    String? defaultUserAgent,
    String? testUrl,
    String? defaultTestUrl,
  }) {
    return GlobalSettingsState(
      userAgent: userAgent ?? this.userAgent,
      defaultUserAgent: defaultUserAgent ?? this.defaultUserAgent,
      testUrl: testUrl ?? this.testUrl,
      defaultTestUrl: defaultTestUrl ?? this.defaultTestUrl,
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
}
