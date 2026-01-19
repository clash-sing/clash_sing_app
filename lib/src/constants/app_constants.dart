import 'dart:ui';

const appLocales = [
  Locale('en'),
  Locale('zh'),
  Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')
];
const double desktopBreakpoint = 720.0;
final ansiEscapeRegex = RegExp(r'\x1B\[[0-9;]*[A-Za-z]');
