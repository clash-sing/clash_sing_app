import 'dart:ui' as ui;

import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Windows 托盘图标：两种状态各一张，按系统要的大小取画好的那一张。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('100%、125%、150%、200% 缩放：取同样大小的那一张', () {
    for (final size in [16, 20, 24, 32]) {
      expect(TrayService.windowsIconFor(connected: true, size: size), 'assets/desktop/tray/cat-connected-$size.png');
      expect(TrayService.windowsIconFor(connected: false, size: size), 'assets/desktop/tray/cat-disconnected-$size.png');
    }
  });

  test('没有同样大小的：取大一号的，缩小比放大清楚；再大也用最大的那一张', () {
    expect(TrayService.windowsIconFor(connected: true, size: 28), endsWith('-32.png'));
    expect(TrayService.windowsIconFor(connected: true, size: 40), endsWith('-64.png'));
    expect(TrayService.windowsIconFor(connected: true, size: 96), endsWith('-64.png'));
    expect(TrayService.windowsIconFor(connected: true, size: 0), endsWith('-16.png'));
  });

  test('每一张都随包，大小和名字一致，背景是透明的', () async {
    for (final connected in [true, false]) {
      for (final size in [16, 20, 24, 32, 64]) {
        final asset = TrayService.windowsIconFor(connected: connected, size: size);
        final data = await rootBundle.load(asset);
        final image = (await (await ui.instantiateImageCodec(data.buffer.asUint8List())).getNextFrame()).image;
        expect((image.width, image.height), (size, size), reason: asset);
        final pixels = (await image.toByteData())!;
        final alphas = [for (var i = 3; i < pixels.lengthInBytes; i += 4) pixels.getUint8(i)];
        expect(alphas, contains(0), reason: '$asset 没有透明的地方');
        expect(alphas.where((a) => a > 200), isNotEmpty, reason: '$asset 是空的');
      }
    }
  });
}
