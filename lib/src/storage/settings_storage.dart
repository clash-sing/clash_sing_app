import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/constants/log_level.dart';
import 'package:clash_sing_app/src/storage/in_memory_storage.dart';
import 'package:clash_sing_app/src/storage/key_value_storage.dart';
import 'package:clash_sing_app/src/storage/mmkv_storage.dart';
import 'package:flutter/material.dart';

class SettingsStorage {
  SettingsStorage._();
  static final _instance = SettingsStorage._();
  static SettingsStorage get instance => _instance;
  factory SettingsStorage() => _instance;

  /// 仅用于单元测试, 用 [InMemoryStorage] 代替默认的 [MmkvStorage]
  static void mockInit() => _storage = InMemoryStorage();

  static KeyValueStorage? _storage;
  static KeyValueStorage get storage => _storage ??= MmkvStorage('app-settings');

  ThemeMode get themeMode {
    final String? modeName = storage.getString(_Keys.themeMode);
    return ThemeMode.values.firstWhere(
      (element) => element.name == modeName,
      orElse: () => ThemeMode.system,
    );
  }

  set themeMode(ThemeMode mode) {
    storage.setString(_Keys.themeMode, mode.name);
  }

  Locale? get appLanguage {
    final languageTag = storage.getString(_Keys.appLanguage);
    if (languageTag?.isNotEmpty == true) {
      for (final locale in appLocales) {
        if (locale.toLanguageTag() == languageTag) {
          return locale;
        }
      }
    }
    return null;
  }

  set appLanguage(Locale? locale) {
    if (locale == null) {
      storage.removeValue(_Keys.appLanguage);
    } else {
      storage.setString(_Keys.appLanguage, locale.toLanguageTag());
    }
  }

  LogLevel? get logLevel {
    final String? level = storage.getString(_Keys.logLevel);
    return LogLevel.fromString(level);
  }

  set logLevel(LogLevel? level) {
    if (level == null) {
      storage.removeValue(_Keys.logLevel);
    } else {
      storage.setString(_Keys.logLevel, level.level);
    }
  }


}

class _Keys {
  static const String themeMode = "theme_mode";
  static const String appLanguage = "app_language";
  static const String logLevel = "proxy_log";
}
