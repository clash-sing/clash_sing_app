import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

part 'settings_state.dart';

/// 应用设置中枢：主题与语言。
///
/// 对齐 fff_vpn 的 SettingsCubit：构造时同步读取持久化值，updateXxx 先写
/// 存储再 emit。同步读取保证 MaterialApp 首帧即为持久化主题（无闪白）。
class SettingsCubit extends Cubit<SettingsState> {
  SettingsCubit() : super(_load());

  static SettingsState _load() {
    final storage = SettingsStorage();
    return SettingsState(
      themeMode: storage.themeMode,
      locale: storage.appLanguage,
    );
  }

  void updateThemeMode(ThemeMode mode) {
    SettingsStorage().themeMode = mode;
    emit(state.copyWith(themeMode: mode));
  }

  void updateLocale(Locale? locale) {
    SettingsStorage().appLanguage = locale;
    emit(state.copyWith(locale: locale));
  }
}
