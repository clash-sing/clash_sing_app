import 'dart:io' as io;

import 'package:clash_sing_app/src/common/emoji_font_loader.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

const _seedColor = Color(0xFF051A48);

// NotoColorEmoji 由 EmojiFontLoader 在启动时注册，
// Segoe UI Emoji 兜底：字体文件缺失时 emoji 退化为单色而非消失。
// Android/iOS/macOS 系统自带 emoji 回退，无需处理。
final List<String> _emojiFallback = io.Platform.isWindows
    ? const [EmojiFontLoader.fontFamily, 'Segoe UI Emoji']
    : const <String>[];

const _lightCustomColors = AppColors(
  latencyLow: Colors.green,
  latencyMedium: Colors.blue,
  latencyHigh: Colors.orange,
  latencyError: Colors.red,
  latencyUnknown: Colors.grey,
  logInfo: Colors.green,
  logDebug: Colors.blue,
  logWarn: Colors.orange,
  logError: Colors.red,
  downloadSpeed: Colors.blue,
  uploadSpeed: Colors.red,
);
const _darkCustomColors = _lightCustomColors;

final _lightColorScheme = ColorScheme.fromSeed(seedColor: _seedColor, brightness: Brightness.light);

final _darkColorScheme = ColorScheme.fromSeed(seedColor: _seedColor, brightness: Brightness.dark);

final _lightTextTheme = ThemeData(
  brightness: Brightness.light,
).textTheme.apply(fontFamilyFallback: _emojiFallback);

final _darkTextTheme = ThemeData(
  brightness: Brightness.dark,
).textTheme.apply(fontFamilyFallback: _emojiFallback);

final ThemeData lightTheme = ThemeData(
  colorScheme: _lightColorScheme,
  textTheme: _lightTextTheme,
  primaryTextTheme: _lightTextTheme,
  appBarTheme: AppBarTheme(
    backgroundColor: _lightColorScheme.surfaceContainer,
    foregroundColor: _lightColorScheme.onSurface,
  ),
  useMaterial3: true,
  extensions: const <ThemeExtension<dynamic>>[_lightCustomColors],
);

final ThemeData darkTheme = ThemeData(
  colorScheme: _darkColorScheme,
  textTheme: _darkTextTheme,
  primaryTextTheme: _darkTextTheme,
  appBarTheme: AppBarTheme(
    backgroundColor: _darkColorScheme.surfaceContainer,
    foregroundColor: _darkColorScheme.onSurface,
  ),
  useMaterial3: true,
  extensions: const <ThemeExtension<dynamic>>[_darkCustomColors],
);
