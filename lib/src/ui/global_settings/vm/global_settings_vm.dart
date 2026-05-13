import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'global_settings_vm.g.dart';

class GlobalSettingsState {
  GlobalSettingsState({required this.userAgent, required this.defaultUserAgent});
  final String userAgent;
  final String defaultUserAgent;
  GlobalSettingsState copyWith({String? userAgent, String? defaultUserAgent}) {
    return GlobalSettingsState(
      userAgent: userAgent ?? this.userAgent,
      defaultUserAgent: defaultUserAgent ?? this.defaultUserAgent,
    );
  }
}

@riverpod
class GlobalSettingsVM extends _$GlobalSettingsVM {
  @override
  Future<GlobalSettingsState> build() async {
    return GlobalSettingsState(
      userAgent: SettingsStorage().userAgent ?? '',
      defaultUserAgent: await UserAgentUtil.getDefaultUserAgent(),
    );
  }

  void updateUserAgent(String userAgent) {
    SettingsStorage().userAgent = userAgent;
    state = AsyncData(state.value!.copyWith(userAgent: userAgent.trim()));
  }
}
