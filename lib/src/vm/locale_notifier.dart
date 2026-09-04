import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'locale_notifier.g.dart';

@riverpod
class LocaleNotifier extends _$LocaleNotifier {
  @override
  Locale? build() {
    return SettingsStorage().appLanguage; // Initial locale
  }

  void setLocale(Locale? newLocale) {
    SettingsStorage().appLanguage = newLocale;
    state = newLocale;
  }
}
