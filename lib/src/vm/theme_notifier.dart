import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'theme_notifier.g.dart';

@riverpod
class ThemeNotifier extends _$ThemeNotifier {
  @override
  ThemeMode build() {
    return SettingsStorage().themeMode; // Initial theme mode
  }

  void setThemeMode(ThemeMode newMode) {
    SettingsStorage().themeMode = newMode;
    state = newMode;
  }
}
