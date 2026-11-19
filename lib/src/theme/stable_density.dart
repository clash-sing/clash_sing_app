import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:flutter/services.dart';

/// 这台设备出厂时的像素比（不随系统「显示大小」设置变）。启动时经原生 channel 查一次。
///
/// 等比放大用它算比例：出厂设置下界面和设计稿比例一致；用户把显示调大或调小时，
/// 界面跟着变，不被拉回去。见 `design_scale.dart`。
class StableDensity {
  StableDensity._();

  static final StableDensity instance = StableDensity._();

  double? _devicePixelRatio;

  /// 查不到（非 Android、旧系统、出错）时为 null：等比放大按当前屏宽算。
  double? get devicePixelRatio => _devicePixelRatio;

  Future<void> init() async {
    try {
      final value = await const MethodChannel(appMethodChannel).invokeMethod<double>('stableDensity');
      _devicePixelRatio = value != null && value > 0 ? value : null;
    } catch (_) {
      _devicePixelRatio = null;
    }
  }
}
