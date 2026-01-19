import 'package:clash_sing_app/src/data/app_settings.dart';
import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'locale_notifier.g.dart';

@riverpod
class LocaleNotifier extends _$LocaleNotifier {
  @override
  Locale? build() {
    return AppSettings().appLanguage; // Initial locale
  }

  void setLocale(Locale? newLocale) {
    AppSettings().appLanguage = newLocale;
    state = newLocale;
  }
}
