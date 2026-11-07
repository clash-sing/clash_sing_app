import 'package:clash_sing_app/src/common/pubspec_reader.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// 构造仅填个性化字段的订阅行,其余列给任意值。
ProfileEntry entryOf({String? userAgent, String? testUrl, bool? allowInsecure}) =>
    ProfileEntry(
      id: 1,
      userOrder: 0,
      name: 'sub',
      url: 'https://example.com/sub',
      userAgent: userAgent,
      testUrl: testUrl,
      allowInsecure: allowInsecure,
    );

void main() {
  setUp(SettingsStorage.mockInit); // 注入 MemoryStorage,隔离 MMKV

  group('resolveUserAgent', () {
    test('profile 定制值优先于全局', () {
      SettingsStorage().userAgent = 'GlobalUA';
      expect(resolveUserAgent(entryOf(userAgent: 'ProfileUA')), 'ProfileUA');
    });

    test('profile 未定制时回退全局设置', () {
      SettingsStorage().userAgent = 'GlobalUA';
      expect(resolveUserAgent(entryOf()), 'GlobalUA');
    });

    test('全局也未设置时为 null(HTTP 客户端用默认 UA)', () {
      expect(resolveUserAgent(entryOf()), isNull);
    });
  });

  group('resolveTestUrl', () {
    test('profile 定制值优先于全局', () {
      SettingsStorage().testUrl = 'https://global.example/204';
      expect(
        resolveTestUrl(entryOf(testUrl: 'https://profile.example/204')),
        'https://profile.example/204',
      );
    });

    test('profile 未定制时回退全局设置', () {
      SettingsStorage().testUrl = 'https://global.example/204';
      expect(resolveTestUrl(entryOf()), 'https://global.example/204');
    });

    test('全局也未设置时回退插件内置默认', () {
      expect(resolveTestUrl(entryOf()), FlutterSingBoxConstants.defaultTestUrl);
    });
  });

  group('resolveAllowInsecure', () {
    test('profile 定制 true 优先于全局 false', () {
      SettingsStorage().allowInsecureConnections = false;
      expect(resolveAllowInsecure(entryOf(allowInsecure: true)), isTrue);
    });

    test('profile 定制 false 优先于全局 true', () {
      SettingsStorage().allowInsecureConnections = true;
      expect(resolveAllowInsecure(entryOf(allowInsecure: false)), isFalse);
    });

    test('profile 未定制(null)时跟随全局设置', () {
      SettingsStorage().allowInsecureConnections = true;
      expect(resolveAllowInsecure(entryOf()), isTrue);
    });

    test('全局默认(未设置)为 false', () {
      expect(resolveAllowInsecure(entryOf()), isFalse);
    });
  });

  group('SettingsStorage.lastRunVersion', () {
    test('未记录时为 null', () {
      expect(SettingsStorage().lastRunVersion, isNull);
    });

    test('写入后读取一致', () {
      SettingsStorage().lastRunVersion = 82;
      expect(SettingsStorage().lastRunVersion, 82);
    });

    test('覆盖写入后读取最新值', () {
      SettingsStorage().lastRunVersion = 82;
      SettingsStorage().lastRunVersion = 90;
      expect(SettingsStorage().lastRunVersion, 90);
    });
  });

  group('PubspecReader.buildNumber', () {
    test('2.1.0+82 → 82', () {
      final pubspec = loadYaml('version: 2.1.0+82') as YamlMap;
      expect(PubspecReader.forTest(pubspec).buildNumber, 82);
    });

    test('2.1.0(缺 +N)→ 0', () {
      final pubspec = loadYaml('version: 2.1.0') as YamlMap;
      expect(PubspecReader.forTest(pubspec).buildNumber, 0);
    });

    test('未初始化(pubspec 为空)→ 0', () {
      expect(PubspecReader.forTest(null).buildNumber, 0);
    });
  });
}
