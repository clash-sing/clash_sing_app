import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 拦截平台 channel：返回 [ret] 或抛 [error]
  void mockChannel(Object? ret, [Object? error]) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(appMethodChannel), (call) async {
      if (error != null) throw error;
      return ret;
    });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(appMethodChannel), null);
  });

  test('channel 返回 true 时 isTv 为 true', () async {
    mockChannel(true);
    final service = TvDetectService.fresh();
    await service.init();
    expect(service.isTv, isTrue);
  });

  test('channel 抛 MissingPluginException（桌面/未实现）时兜底为 false', () async {
    mockChannel(null, MissingPluginException());
    final service = TvDetectService.fresh();
    await service.init();
    expect(service.isTv, isFalse);
  });
}
