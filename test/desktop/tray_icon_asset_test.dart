import 'dart:math';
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

  test('Windows 10 的 18362 版以前任务栏只有深色，也没有记深浅的设置：不让托盘库上色，直接用白色的原图', () {
    expect(TrayService.windowsTintsIcon('"Windows 10 Enterprise LTSC 2019" 10.0 (Build 17763)'), isFalse);
    expect(TrayService.windowsTintsIcon('"Windows 10 Pro" 10.0 (Build 18362)'), isTrue);
    expect(TrayService.windowsTintsIcon('"Windows 11 Home" 10.0 (Build 26100)'), isTrue);
    // 认不出版本：按新系统
    expect(TrayService.windowsTintsIcon('Windows'), isTrue);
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
        // 没连的整张调到七成：小图标上睁眼闭眼看不清，靠深浅区分。再淡在深色任务栏上就看不清了，
        // 那里半透明的地方会比图上更暗（托盘库和任务栏各乘了一次透明度）。
        expect(alphas.reduce(max), connected ? greaterThan(200) : inInclusiveRange(170, 190), reason: asset);
      }
    }
  });
}
