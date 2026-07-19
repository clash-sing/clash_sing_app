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
}
