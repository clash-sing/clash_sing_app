import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'global_settings_vm.g.dart';

class GlobalSettingsState {
  GlobalSettingsState({required this.userAgent});
  final String userAgent;
  GlobalSettingsState copyWith({String? userAgent}) {
    return GlobalSettingsState(userAgent: userAgent ?? this.userAgent);
  }
}

@riverpod
class GlobalSettingsVM extends _$GlobalSettingsVM {
  @override
  Future<GlobalSettingsState> build() async {
    final userAgent = SettingsStorage().userAgent ?? await UserAgentUtil.getDefaultUserAgent();
    return GlobalSettingsState(userAgent: userAgent);
  }
}
