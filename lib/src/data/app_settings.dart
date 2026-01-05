import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:flutter/material.dart';
import 'package:mmkv/mmkv.dart';

class AppSettings {
  AppSettings._();
  static final instance = AppSettings._();
  factory AppSettings() => instance;

  MMKV? _mmkv;
  MMKV get mmkv {
    _mmkv ??= MMKV("app-settings");
    return _mmkv!;
  }

  ThemeMode get themeMode {
    final String? modeName = mmkv.decodeString(_Keys.themeMode);
    return ThemeMode.values.firstWhere(
      (element) => element.name == modeName,
      orElse: () => ThemeMode.system,
    );
  }

  set themeMode(ThemeMode mode) {
    mmkv.encodeString(_Keys.themeMode, mode.name);
  }

  Locale? get appLanguage {
    final languageTag = mmkv.decodeString(_Keys.appLanguage);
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
      mmkv.removeValue(_Keys.appLanguage);
    } else {
      mmkv.encodeString(_Keys.appLanguage, locale.toLanguageTag());
    }
  }
}

class _Keys {
  static const String themeMode = "theme_mode";
  static const String appLanguage = "app_language";
}
