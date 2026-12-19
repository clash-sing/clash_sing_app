import 'dart:ui';

import 'package:clash_sing_app/src/desktop/initial_window.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const preferred = Size(856, 700);
  const minimum = minimumWindowSize;

  test('可用区域放得下时用默认尺寸', () {
    expect(
      fitInitialWindowSize(preferred: preferred, minimum: minimum, available: const Size(1920, 1040)),
      preferred,
    );
  });

  test('可用区域比默认尺寸矮时，高度收到可用区域以内，宽度不变', () {
    // 1440×900 的屏幕、125% 缩放、任务栏高 48：可用区域是 1152×672
    expect(
      fitInitialWindowSize(preferred: preferred, minimum: minimum, available: const Size(1152, 672)),
      const Size(856, 672),
    );
  });

  test('可用区域比默认尺寸窄时，宽度收到可用区域以内', () {
    expect(
      fitInitialWindowSize(preferred: preferred, minimum: minimum, available: const Size(800, 1000)),
      const Size(800, 700),
    );
  });

  test('可用区域比最小尺寸还小时，不小于最小尺寸', () {
    expect(
      fitInitialWindowSize(preferred: preferred, minimum: minimum, available: const Size(360, 500)),
      minimum,
    );
  });

  test('取不到可用区域时用默认尺寸', () {
    expect(fitInitialWindowSize(preferred: preferred, minimum: minimum), preferred);
    expect(
      fitInitialWindowSize(preferred: preferred, minimum: minimum, available: Size.zero),
      preferred,
    );
  });

  test('窗口放得下时居中：在可用区域的正中', () {
    expect(
      initialWindowPosition(size: preferred, origin: Offset.zero, available: const Size(1920, 1040)),
      const Offset(532, 170),
    );
    expect(
      initialWindowPosition(size: const Size(856, 672), origin: Offset.zero, available: const Size(1152, 672)),
      const Offset(148, 0),
    );
  });

  test('窗口放得下时居中：可用区域的左上角不在原点时（菜单栏、任务栏在上边或左边），位置加上左上角', () {
    expect(
      initialWindowPosition(size: preferred, origin: const Offset(0, 25), available: const Size(1440, 875)),
      const Offset(292, 112.5),
    );
  });

  test('窗口比可用区域大：只是高出时，顶边对齐可用区域的顶边，不往上超出', () {
    // 1366×768 的屏幕、150% 缩放：可用区域约 911×480
    expect(
      initialWindowPosition(size: const Size(856, 600), origin: Offset.zero, available: const Size(911, 480)),
      const Offset(27.5, 0),
    );
  });

  test('窗口比可用区域大：只是宽出时，左边对齐可用区域的左边，不往左超出', () {
    expect(
      initialWindowPosition(size: const Size(400, 600), origin: const Offset(10, 30), available: const Size(360, 700)),
      const Offset(10, 80),
    );
  });

  test('窗口比可用区域大：宽和高都超出时，左上角对齐可用区域的左上角', () {
    expect(
      initialWindowPosition(size: minimum, origin: const Offset(10, 30), available: const Size(360, 500)),
      const Offset(10, 30),
    );
  });
}
