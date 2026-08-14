import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';

const _seedColor = Colors.deepPurple;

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

final _lightColorScheme = ColorScheme.fromSeed(
  seedColor: _seedColor,
  brightness: Brightness.light,
);

final _darkColorScheme = ColorScheme.fromSeed(
  seedColor: _seedColor,
  brightness: Brightness.dark,
);

final _lightTextTheme = ThemeData(brightness: Brightness.light).textTheme;

final _darkTextTheme = ThemeData(brightness: Brightness.dark).textTheme;

final ThemeData lightTheme = ThemeData(
  colorScheme: _lightColorScheme,
  textTheme: _lightTextTheme,
  appBarTheme: AppBarTheme(
    backgroundColor: _lightColorScheme.surfaceContainer,
    foregroundColor: _lightColorScheme.onSurface,
  ),
  useMaterial3: true,
  extensions: const <ThemeExtension<dynamic>>[
    _lightCustomColors,
  ],
);

final ThemeData darkTheme = ThemeData(
  colorScheme: _darkColorScheme,
  textTheme: _darkTextTheme,
  appBarTheme: AppBarTheme(
    backgroundColor: _darkColorScheme.surfaceContainer,
    foregroundColor: _darkColorScheme.onSurface,
  ),
  useMaterial3: true,
  extensions: const <ThemeExtension<dynamic>>[
    _darkCustomColors,
  ],
);
