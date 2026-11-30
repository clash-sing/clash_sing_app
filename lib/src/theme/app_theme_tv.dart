import 'dart:io' as io;

import 'package:clash_sing_app/src/common/emoji_font_loader.dart';
import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

/// TV 用的主题：开发分支原来那一套，原样保留。
///
/// 手机（和共用手机页面的桌面）换了新界面的主题（`app_theme.dart`）。TV 的形态和交互不一样，
/// 新界面没有在 TV 上验证过，所以 TV 不跟着换。
const _seedColor = Color(0xFF051A48);

// NotoColorEmoji 由 EmojiFontLoader 在启动时注册，
// Segoe UI Emoji 兜底：字体文件缺失时 emoji 退化为单色而非消失。
// Android/iOS/macOS 系统自带 emoji 回退，无需处理。
final List<String> _emojiFallback = io.Platform.isWindows
    ? const [EmojiFontLoader.fontFamily, 'Segoe UI Emoji']
    : const <String>[];

// 状态色分浅色、深色两套：同一个色值放在两种底色上，总有一边对比度不够。
// 延迟三档用绿 / 琥珀 / 橙红（由好到差），不再用蓝色表示「一般」。
const _lightCustomColors = AppColors(
  latencyLow: Color(0xFF2E7D32),
  latencyMedium: Color(0xFFB26A00),
  latencyHigh: Color(0xFFD84315),
  latencyError: Color(0xFFC62828),
  latencyUnknown: Color(0xFF757575),
  logInfo: Colors.green,
  logDebug: Colors.blue,
  logWarn: Colors.orange,
  logError: Colors.red,
  downloadSpeed: Colors.blue,
  uploadSpeed: Colors.red,
  connected: Color(0xFF2E7D32),
);
const _darkCustomColors = AppColors(
  latencyLow: Color(0xFF81C784),
  latencyMedium: Color(0xFFFFCA28),
  latencyHigh: Color(0xFFFF8A65),
  latencyError: Color(0xFFEF9A9A),
  latencyUnknown: Color(0xFF9E9E9E),
  logInfo: Colors.green,
  logDebug: Colors.blue,
  logWarn: Colors.orange,
  logError: Colors.red,
  downloadSpeed: Colors.blue,
  uploadSpeed: Colors.red,
  connected: Color(0xFF81C784),
);

final _lightColorScheme = ColorScheme.fromSeed(seedColor: _seedColor, brightness: Brightness.light);

final _darkColorScheme = ColorScheme.fromSeed(seedColor: _seedColor, brightness: Brightness.dark);

final _lightTextTheme = ThemeData(
  brightness: Brightness.light,
).textTheme.apply(fontFamilyFallback: _emojiFallback);

final _darkTextTheme = ThemeData(
  brightness: Brightness.dark,
).textTheme.apply(fontFamilyFallback: _emojiFallback);

final ThemeData tvLightTheme = ThemeData(
  colorScheme: _lightColorScheme,
  textTheme: _lightTextTheme,
  primaryTextTheme: _lightTextTheme,
  appBarTheme: AppBarTheme(
    backgroundColor: _lightColorScheme.surfaceContainer,
    foregroundColor: _lightColorScheme.onSurface,
  ),
  // 卡片用色阶分层（Material 3 的 tonal elevation），不用阴影
  cardTheme: CardThemeData(
    elevation: 0,
    color: _lightColorScheme.surfaceContainer,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
  ),
  useMaterial3: true,
  extensions: const <ThemeExtension<dynamic>>[_lightCustomColors],
);

final ThemeData tvDarkTheme = ThemeData(
  colorScheme: _darkColorScheme,
  textTheme: _darkTextTheme,
  primaryTextTheme: _darkTextTheme,
  appBarTheme: AppBarTheme(
    backgroundColor: _darkColorScheme.surfaceContainer,
    foregroundColor: _darkColorScheme.onSurface,
  ),
  // 卡片用色阶分层（Material 3 的 tonal elevation），不用阴影
  cardTheme: CardThemeData(
    elevation: 0,
    color: _darkColorScheme.surfaceContainer,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(16))),
  ),
  useMaterial3: true,
  extensions: const <ThemeExtension<dynamic>>[_darkCustomColors],
);
