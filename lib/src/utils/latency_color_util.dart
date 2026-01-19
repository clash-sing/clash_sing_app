import 'dart:ui';

import 'package:clash_sing_app/src/theme/app_colors.dart';

class LatencyColorUtil {
  static Color getColor(int? latency, AppColors appColors) {
    if (latency == null || latency < 0) {
      return appColors.latencyError;
    } else if (latency == 0) {
      return appColors.latencyUnknown;
    } else if (latency < 250) {
      return appColors.latencyLow;
    } else if (latency < 400) {
      return appColors.latencyMedium;
    } else {
      return appColors.latencyHigh;
    }
  }
}