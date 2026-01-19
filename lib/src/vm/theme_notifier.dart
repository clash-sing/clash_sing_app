import 'package:clash_sing_app/src/data/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'theme_notifier.g.dart';

@riverpod
class ThemeNotifier extends _$ThemeNotifier {
  @override
  ThemeMode build() {
    return AppSettings().themeMode; // Initial theme mode
  }

  void setThemeMode(ThemeMode newMode) {
    AppSettings().themeMode = newMode;
    state = newMode;
  }
}