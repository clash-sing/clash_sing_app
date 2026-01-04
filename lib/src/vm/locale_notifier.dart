import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'locale_notifier.g.dart';

@riverpod
class LocaleNotifier extends _$LocaleNotifier {
  @override
  Locale? build() {
    return null; // Initial locale
  }

  void setLocale(Locale? newLocale) {
    state = newLocale;
  }
}
