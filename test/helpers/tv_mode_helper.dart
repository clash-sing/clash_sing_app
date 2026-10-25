import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 让 [TvDetectService.instance] 进入指定形态：模拟原生 channel 返回值后调用
/// 一次 init。每个测试文件运行在独立 isolate，实例状态不跨文件共享；
/// 文件内用 [resetTvMode] 恢复默认（非 TV）。
Future<void> setTvMode(bool isTv) async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel(appMethodChannel),
        (call) async => isTv,
      );
  await TvDetectService.instance.init();
}

/// 清除 channel mock 并恢复非 TV 形态（channel 抛 MissingPluginException 时
/// init 兜底为 false，与桌面/未实现平台一致）。
Future<void> resetTvMode() async {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(const MethodChannel(appMethodChannel), null);
  await TvDetectService.instance.init();
}
