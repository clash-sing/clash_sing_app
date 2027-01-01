import 'dart:ui';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(SettingsStorage.mockInit); // 注入 MemoryStorage,隔离 MMKV

  group('minimizeToTray', () {
    test('未设置时默认为 true', () {
      expect(SettingsStorage().minimizeToTray, isTrue);
    });

    test('设为 false 后读取为 false', () {
      SettingsStorage().minimizeToTray = false;
      expect(SettingsStorage().minimizeToTray, isFalse);
    });

    test('从 false 再设回 true 读取为 true', () {
      SettingsStorage().minimizeToTray = false;
      SettingsStorage().minimizeToTray = true;
      expect(SettingsStorage().minimizeToTray, isTrue);
    });
  });

  group('keepProxyOnExit', () {
    test('未设置时默认为 false', () {
      expect(SettingsStorage().keepProxyOnExit, isFalse);
    });

    test('设为 true 后读取为 true', () {
      SettingsStorage().keepProxyOnExit = true;
      expect(SettingsStorage().keepProxyOnExit, isTrue);
    });

    test('从 true 再设回 false 读取为 false', () {
      SettingsStorage().keepProxyOnExit = true;
      SettingsStorage().keepProxyOnExit = false;
      expect(SettingsStorage().keepProxyOnExit, isFalse);
    });
  });

  group('proxiesSortMode', () {
    test('未设置时默认为 def', () {
      expect(SettingsStorage().proxiesSortMode, ProxiesSortMode.def);
    });

    test('设置后读取一致', () {
      SettingsStorage().proxiesSortMode = ProxiesSortMode.delay;
      expect(SettingsStorage().proxiesSortMode, ProxiesSortMode.delay);
    });

    test('存储值非法时回退到 def', () {
      SettingsStorage().proxiesSortMode = ProxiesSortMode.name;
      // 直接写入非法原始值,模拟旧版本/损坏数据
      SettingsStorage.storage.setString('proxies_sort_mode', 'bogus');
      expect(SettingsStorage().proxiesSortMode, ProxiesSortMode.def);
    });
  });

  group('窗口上次的位置和尺寸', () {
    test('没存过：null，不是最大化', () {
      expect(SettingsStorage().windowBounds, isNull);
      expect(SettingsStorage().windowMaximized, isFalse);
    });
    test('位置、尺寸和缩放一起存，一起读回', () {
      SettingsStorage().windowBounds = (bounds: const Rect.fromLTWH(10.5, 20, 900, 700), scale: 1.25);
      SettingsStorage().windowMaximized = true;
      expect(SettingsStorage().windowBounds?.bounds, const Rect.fromLTWH(10.5, 20, 900, 700));
      expect(SettingsStorage().windowBounds?.scale, 1.25);
      expect(SettingsStorage().windowMaximized, isTrue);
    });
    test('存的内容坏了：当没存过', () {
      SettingsStorage.storage.setString('window_bounds', '1,2,x');
      expect(SettingsStorage().windowBounds, isNull);
    });
    test('只有位置和尺寸、没有缩放：当没存过', () {
      SettingsStorage.storage.setString('window_bounds', '10,20,900,700');
      expect(SettingsStorage().windowBounds, isNull);
    });
    test('缩放不是正数：当没存过', () {
      SettingsStorage.storage.setString('window_bounds', '10,20,900,700,0');
      expect(SettingsStorage().windowBounds, isNull);
      SettingsStorage.storage.setString('window_bounds', '10,20,900,700,-1.5');
      expect(SettingsStorage().windowBounds, isNull);
    });
  });
}
