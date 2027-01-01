import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// 鼠标操作的平台上的尺寸是一组按平台取的值：别的数都从行高算出来。
void main() {
  test('别的尺寸从按钮的高度算出来：圆角是它的一半；按手指定的高度矮「48 减它」', () {
    const dense = PointerMetrics(
      readout: 24,
      segment: 26,
      control: 30,
      primary: 34,
      row: 34,
      cell: 40,
      gap: 2,
      nav: 36,
      navGap: 2,
    );
    expect(dense.radius, const BorderRadius.all(Radius.circular(15)));
    expect(dense.extent(48), 30);
    expect(dense.extent(52), 34);
    // 最矮 28；本来就不到 28 的不动
    expect(dense.extent(40), 28);
    expect(dense.extent(20), 20);
  });

  test('三个鼠标操作的平台各有自己的一组；现在取同样的数', () {
    for (final platform in [TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux]) {
      final m = PointerMetrics.of(platform);
      expect(m.row, 40, reason: '$platform');
      expect(m.cell, 55, reason: '$platform');
      expect(m.control, 36, reason: '$platform');
      expect(m.extent(48), 36, reason: '$platform');
    }
  });

  test('当前平台的那一组：PointerDensity 和 pointerExtent 都从它取', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      expect(PointerDensity.row, PointerMetrics.of(TargetPlatform.macOS).row);
      expect(PointerDensity.radius, PointerMetrics.of(TargetPlatform.macOS).radius);
      expect(pointerExtent(48), PointerMetrics.of(TargetPlatform.macOS).extent(48));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    // 触控的平台：按手指定的高度原样返回
    expect(pointerExtent(48), 48);
  });
}
