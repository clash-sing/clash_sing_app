import 'package:material_ui/material_ui.dart';

class AppColors extends ThemeExtension<AppColors> {
  final Color latencyLow;
  final Color latencyMedium ;
  final Color latencyHigh;
  final Color latencyError;
  final Color latencyUnknown;
  final Color logDebug;
  final Color logInfo;
  final Color logWarn;
  final Color logError;
  final Color downloadSpeed;
  final Color uploadSpeed;

  const AppColors({
    required this.latencyLow,
    required this.latencyMedium,
    required this.latencyHigh,
    required this.latencyError,
    required this.latencyUnknown,
    required this.logDebug,
    required this.logInfo,
    required this.logWarn,
    required this.logError,
    required this.downloadSpeed,
    required this.uploadSpeed,
  });

  @override
  ThemeExtension<AppColors> copyWith({
    Color? latencyLow,
    Color? latencyMedium,
    Color? latencyHigh,
    Color? latencyError,
    Color? latencyUnknown,
    Color? logDebug,
    Color? logInfo,
    Color? logWarn,
    Color? logError,
    Color? downloadSpeed,
    Color? uploadSpeed,
  }) {
    return AppColors(
      latencyLow: latencyLow ?? this.latencyLow,
      latencyMedium: latencyMedium ?? this.latencyMedium,
      latencyHigh: latencyHigh ?? this.latencyHigh,
      latencyError: latencyError ?? this.latencyError,
      latencyUnknown: latencyUnknown ?? this.latencyUnknown,
      logDebug: logDebug ?? this.logDebug,
      logInfo: logInfo ?? this.logInfo,
      logWarn: logWarn ?? this.logWarn,
      logError: logError ?? this.logError,
      downloadSpeed: downloadSpeed ?? this.downloadSpeed,
      uploadSpeed: uploadSpeed ?? this.uploadSpeed,
    );
  }

  @override
  ThemeExtension<AppColors> lerp(covariant ThemeExtension<AppColors>? other, double t,) {
    if (other is! AppColors) {
      return this;
    }
    return AppColors(
      latencyLow: Color.lerp(latencyLow, other.latencyLow, t)!,
      latencyMedium: Color.lerp(latencyMedium, other.latencyMedium, t)!,
      latencyHigh: Color.lerp(latencyHigh, other.latencyHigh, t)!,
      latencyError: Color.lerp(latencyError, other.latencyError, t)!,
      latencyUnknown: Color.lerp(latencyUnknown, other.latencyUnknown, t)!,
      logDebug: Color.lerp(logDebug, other.logDebug, t)!,
      logInfo: Color.lerp(logInfo, other.logInfo, t)!,
      logWarn: Color.lerp(logWarn, other.logWarn, t)!,
      logError: Color.lerp(logError, other.logError, t)!,
      downloadSpeed: Color.lerp(downloadSpeed, other.downloadSpeed, t)!,
      uploadSpeed: Color.lerp(uploadSpeed, other.uploadSpeed, t)!,
    );
  }

}