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

  String get themeMode {
    return mmkv.decodeString(_Keys.themeMode) ?? "system";
  }
  set themeMode(String value) {
    mmkv.encodeString(_Keys.themeMode, value);
  }

  String get appLanguage {
    return mmkv.decodeString(_Keys.appLanguage) ?? "en";
  }
  set appLanguage(String value) {
    mmkv.encodeString(_Keys.appLanguage, value);
  }
}

class _Keys {
  static const String themeMode = "theme_mode";
  static const String appLanguage = "app_language";
}