import 'package:flutter/material.dart';

class AppColors extends ThemeExtension<AppColors> {
  final Color latencyLow;
  final Color latencyMedium ;
  final Color latencyHigh;
  final Color latencyError;
  final Color latencyUnknown;

  const AppColors({
    required this.latencyLow,
    required this.latencyMedium,
    required this.latencyHigh,
    required this.latencyError,
    required this.latencyUnknown,
  });

  @override
  ThemeExtension<AppColors> copyWith({
    Color? latencyLow,
    Color? latencyMedium,
    Color? latencyHigh,
    Color? latencyError,
    Color? latencyUnknown,
  }) {
    return AppColors(
      latencyLow: latencyLow ?? this.latencyLow,
      latencyMedium: latencyMedium ?? this.latencyMedium,
      latencyHigh: latencyHigh ?? this.latencyHigh,
      latencyError: latencyError ?? this.latencyError,
      latencyUnknown: latencyUnknown ?? this.latencyUnknown,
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
    );
  }

}