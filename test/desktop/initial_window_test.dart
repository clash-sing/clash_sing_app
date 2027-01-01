import 'dart:ui';

import 'package:clash_sing_app/src/desktop/initial_window.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('上次的窗口位置', restoredBoundsTests);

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

  group('窗口能拖到的最小尺寸', () {
    test('平常是 520×600；屏幕的可用高度不到 600 时跟着变矮，窗口底边不落到任务栏后面', () {
      expect(minimumWindowSizeFor(const Size(1920, 1040)), minimumWindowSize);
      // 1366×768 的屏幕、125% 缩放、任务栏高 48
      expect(minimumWindowSizeFor(const Size(1093, 566)), const Size(520, 566));
    });

    test('取不到可用区域时是 520×600', () {
      expect(minimumWindowSizeFor(null), minimumWindowSize);
      expect(minimumWindowSizeFor(Size.zero), minimumWindowSize);
    });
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

/// 上次关掉时窗口在哪、多大：下次照着开。上次的位置现在落在所有屏幕外面（换了显示器）时不用。
void restoredBoundsTests() {
  const minimum = Size(400, 600);
  const screen = Rect.fromLTWH(0, 0, 1920, 1040);
  const right = Rect.fromLTWH(1920, 0, 1920, 1040);

  Rect? restore(Rect? saved, List<Rect> displays, {double savedScale = 1.0, double scale = 1.0}) =>
      restoredWindowBounds(saved: saved, savedScale: savedScale, scale: scale, displays: displays, minimum: minimum);

  test('上次的位置在屏幕里：照着开', () {
    const saved = Rect.fromLTWH(300, 120, 900, 700);
    expect(restore(saved, [screen]), saved);
  });

  test('上次在第二块屏幕上，现在只剩一块：不用，回到默认', () {
    const saved = Rect.fromLTWH(2200, 100, 900, 700);
    expect(restore(saved, [screen]), isNull);
    expect(restore(saved, [screen, right]), saved);
  });

  test('标题栏落在屏幕上边外面（拖不回来）：不用', () {
    const saved = Rect.fromLTWH(300, -200, 900, 700);
    expect(restore(saved, [screen]), isNull);
  });

  test('比最小尺寸还小（存坏了）：不用；没存过：不用', () {
    expect(restore(const Rect.fromLTWH(0, 0, 100, 100), [screen]), isNull);
    expect(restore(null, [screen]), isNull);
  });

  test('窗口一大半在屏幕外、标题栏还露着一截能拖：照着开', () {
    const saved = Rect.fromLTWH(1700, 300, 900, 700);
    expect(restore(saved, [screen]), saved);
  });

  // 接着大屏时存下的大窗口，换到小屏幕以后标题栏还在屏幕上，但窗口比屏幕大，下面伸到屏幕外
  test('上次的尺寸比标题栏所在那块屏幕的可用区域大：不用，回到默认', () {
    const small = Rect.fromLTWH(0, 0, 1366, 728);
    expect(restore(const Rect.fromLTWH(0, 0, 1600, 1000), [small]), isNull);
    expect(restore(const Rect.fromLTWH(0, 0, 1000, 1000), [small]), isNull);
    expect(restore(const Rect.fromLTWH(0, 0, 1600, 700), [small]), isNull);
    expect(restore(const Rect.fromLTWH(0, 0, 1366, 728), [small]), const Rect.fromLTWH(0, 0, 1366, 728));
  });

  void onPlatform(TargetPlatform platform) {
    debugDefaultTargetPlatformOverride = platform;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
  }

  // Windows 上窗口的范围包含左右和下边看不见的边框（约 7 像素）：贴边成整屏高的窗口，存下来的
  // 尺寸比可用区域大一点，仍是放得下的窗口
  test('Windows 上只比可用区域大出看不见的边框（贴边后的窗口）：照着开；再大就不用', () {
    onPlatform(TargetPlatform.windows);
    const small = Rect.fromLTWH(0, 0, 1366, 728);
    const snapped = Rect.fromLTWH(-7, 0, 697, 735);
    expect(restore(snapped, [small]), snapped);
    expect(restore(const Rect.fromLTWH(0, 0, 1366 + 16, 728 + 16), [small]), const Rect.fromLTWH(0, 0, 1366 + 16, 728 + 16));
    expect(restore(const Rect.fromLTWH(0, 0, 1366, 728 + 17), [small]), isNull);
    expect(restore(const Rect.fromLTWH(0, 0, 1366 + 17, 728), [small]), isNull);
  });

  // 余量只给 Windows：别的平台窗口范围里没有那圈边框，大出一点也是放不下
  test('macOS 上比可用区域大出几像素：不用', () {
    onPlatform(TargetPlatform.macOS);
    const small = Rect.fromLTWH(0, 0, 1366, 728);
    expect(restore(const Rect.fromLTWH(0, 0, 1366, 738), [small]), isNull);
  });

  // Windows：逻辑像素按存的时候窗口所在屏幕的缩放换算；启动窗口的缩放不同时，同样的逻辑像素
  // 换回物理像素落在别的地方，可能在所有屏幕外面
  test('Windows 上存的时候的缩放和现在的不同：不用，回到默认', () {
    onPlatform(TargetPlatform.windows);
    const saved = Rect.fromLTWH(2200, 100, 900, 700);
    expect(restore(saved, [screen, right], savedScale: 1.0, scale: 1.5), isNull);
    expect(restore(saved, [screen, right], savedScale: 1.5, scale: 1.0), isNull);
  });

  test('Windows 上存的时候的缩放和现在的相同：照着开', () {
    onPlatform(TargetPlatform.windows);
    const saved = Rect.fromLTWH(300, 120, 900, 700);
    expect(restore(saved, [screen], savedScale: 1.5, scale: 1.5), saved);
  });

  test('Windows 上没存过缩放：不用', () {
    onPlatform(TargetPlatform.windows);
    const saved = Rect.fromLTWH(300, 120, 900, 700);
    expect(
      restoredWindowBounds(saved: saved, savedScale: null, scale: 1.0, displays: [screen], minimum: minimum),
      isNull,
    );
  });

  // macOS 的窗口坐标是点，和屏幕的缩放无关：内置 2x 屏加外接 1x 屏时两个缩放总是不同，也要照着开
  test('macOS 上存的时候的缩放和现在的不同：照着开', () {
    onPlatform(TargetPlatform.macOS);
    const saved = Rect.fromLTWH(2200, 100, 900, 700);
    expect(restore(saved, [screen, right], savedScale: 1.0, scale: 2.0), saved);
    expect(restore(saved, [screen, right], savedScale: 2.0, scale: 1.0), saved);
    // 位置落在所有屏幕外面时照旧不用
    expect(restore(saved, [screen], savedScale: 1.0, scale: 2.0), isNull);
  });
}
