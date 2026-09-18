import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'tv_detect.g.dart';

/// TV 设备形态检测：启动时经原生 channel 查询一次，结果全程不变。
///
/// 单例模式与 TrayService 一致；[fresh] 仅供测试构造隔离实例。
class TvDetectService {
  TvDetectService._();

  /// 测试用：构造隔离实例，不影响 [instance]
  factory TvDetectService.fresh() => TvDetectService._();

  static final TvDetectService instance = TvDetectService._();

  bool _isTv = false;
  bool get isTv => _isTv;

  /// 双重检测在原生侧完成（uiMode == TELEVISION 或 hasSystemFeature(leanback)）。
  /// 非 Android 平台 channel 抛 MissingPluginException，兜底 false。
  Future<void> init() async {
    try {
      final result = await const MethodChannel(appMethodChannel).invokeMethod<bool>('isTv');
      _isTv = result ?? false;
    } catch (_) {
      _isTv = false;
    }
  }
}

@riverpod
bool isTv(Ref ref) => TvDetectService.instance.isTv;
