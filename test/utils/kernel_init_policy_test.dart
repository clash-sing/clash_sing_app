import 'package:clash_sing_app/src/utils/kernel_init_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('shouldInitKernel', () {
    test('Android 平台需要初始化内核', () {
      expect(
        shouldInitKernel(isAndroid: true, isWindows: false, isMacOS: false),
        isTrue,
      );
    });

    test('Windows 平台需要初始化内核', () {
      expect(
        shouldInitKernel(isAndroid: false, isWindows: true, isMacOS: false),
        isTrue,
      );
    });

    test('macOS 平台需要初始化内核', () {
      expect(
        shouldInitKernel(isAndroid: false, isWindows: false, isMacOS: true),
        isTrue,
      );
    });

    test('iOS/Linux 等无内核实现的平台跳过初始化', () {
      expect(
        shouldInitKernel(isAndroid: false, isWindows: false, isMacOS: false),
        isFalse,
      );
    });
  });
}
