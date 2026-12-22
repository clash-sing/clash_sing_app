import 'dart:io';

import 'package:clash_sing_app/src/common/cjk_font_loader.dart';
import 'package:flutter/foundation.dart' show FlutterError;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// 记下读了哪些资源；fail 为 true 时每次读取都失败（模拟资源缺失），
/// failKey 只让这一个文件读取失败。
class _RecordingBundle extends CachingAssetBundle {
  _RecordingBundle({this.fail = false, this.failKey});

  final bool fail;
  final String? failKey;
  final List<String> loaded = [];

  @override
  Future<ByteData> load(String key) async {
    loaded.add(key);
    if (fail || key == failKey) throw FlutterError('Unable to load asset: "$key".');
    return rootBundle.load(key);
  }
}

/// TrueType 文件里某张表的起点（表目录：每条 16 字节，标签、校验和、偏移、长度）。
int _table(ByteData data, String name) {
  final numTables = data.getUint16(4);
  for (var i = 0; i < numTables; i++) {
    final record = 12 + i * 16;
    final tag = String.fromCharCodes([for (var j = 0; j < 4; j++) data.getUint8(record + j)]);
    if (tag == name) return data.getUint32(record + 8);
  }
  throw StateError('没有 $name 表');
}

ByteData _read(String path) => ByteData.sublistView(File(path).readAsBytesSync());

/// OS/2 表里的 usWeightClass（表内偏移 4，大端 16 位）。
int _usWeightClass(String path) {
  final data = _read(path);
  return data.getUint16(_table(data, 'OS/2') + 4);
}

/// cmap 里（Windows Unicode BMP 的 format 4 子表）有字形的码位。
Set<int> _codePoints(String path) {
  final data = _read(path);
  final cmap = _table(data, 'cmap');
  for (var i = 0; i < data.getUint16(cmap + 2); i++) {
    final record = cmap + 4 + i * 8;
    final sub = cmap + data.getUint32(record + 4);
    if (data.getUint16(record) != 3 || data.getUint16(record + 2) != 1 || data.getUint16(sub) != 4) continue;
    final segments = data.getUint16(sub + 6) ~/ 2;
    final ends = sub + 14;
    final starts = ends + segments * 2 + 2;
    final deltas = starts + segments * 2;
    final offsets = deltas + segments * 2;
    final result = <int>{};
    for (var s = 0; s < segments; s++) {
      final end = data.getUint16(ends + s * 2);
      final start = data.getUint16(starts + s * 2);
      final delta = data.getUint16(deltas + s * 2);
      final rangeOffset = data.getUint16(offsets + s * 2);
      for (var c = start; c <= end && c != 0xFFFF; c++) {
        final raw = rangeOffset == 0 ? c : data.getUint16(offsets + s * 2 + rangeOffset + (c - start) * 2);
        final glyph = rangeOffset != 0 && raw == 0 ? 0 : (raw + delta) & 0xFFFF;
        if (glyph != 0) result.add(c);
      }
    }
    return result;
  }
  throw StateError('$path 没有 format 4 的 cmap 子表');
}

/// Windows 随包的中文字体（GB2312 子集，常规和粗体两档）：只在 Windows 上注册，失败时退回系统字体。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('不是 Windows：不读字体文件，不注册', () async {
    final bundle = _RecordingBundle();
    expect(await CjkFontLoader.load(isWindows: false, bundle: bundle), isFalse);
    expect(bundle.loaded, isEmpty);
  });

  test('Windows：读常规和粗体两个文件，返回 true', () async {
    final bundle = _RecordingBundle();
    expect(await CjkFontLoader.load(isWindows: true, bundle: bundle), isTrue);
    expect(bundle.loaded, unorderedEquals(['assets/fonts/CsSansSC-400.ttf', 'assets/fonts/CsSansSC-700.ttf']));
  });

  test('字体文件读不到：返回 false，不抛异常（汉字落回系统字体）', () async {
    final bundle = _RecordingBundle(fail: true);
    expect(await CjkFontLoader.load(isWindows: true, bundle: bundle), isFalse);
    expect(bundle.loaded, isNotEmpty);
  });

  test('只有一个文件读不到：返回 false', () async {
    final bundle = _RecordingBundle(failKey: 'assets/fonts/CsSansSC-700.ttf');
    expect(await CjkFontLoader.load(isWindows: true, bundle: bundle), isFalse);
  });

  test('两个文件的字重是 400 和 700（FontLoader 按文件里的字重区分两档）', () {
    expect([for (final file in CjkFontLoader.assets) _usWeightClass(file)], [400, 700]);
  });

  test('只带汉字和中文标点：不带希腊、西里尔字母和拼音带调字母（这些字母用的字体不变：希腊、西里尔字母仍由微软雅黑画，一个词里不换字体）', () {
    for (final file in CjkFontLoader.assets) {
      final points = _codePoints(file);
      expect(points, containsAll([0x4E2D, 0x6587, 0x3001, 0xFF0C]), reason: '$file：汉字、顿号、全角逗号');
      for (final c in [0x0410, 0x0430, 0x0451, 0x0391, 0x03B1, 0x00E9, 0x0101, 0x01DC]) {
        expect(points, isNot(contains(c)), reason: '$file 带了 U+${c.toRadixString(16).toUpperCase().padLeft(4, '0')}');
      }
    }
  });

  test('只进 Windows 包：文件放在只给 Windows 的 assets/fonts/ 目录下，不进 fonts 段', () {
    final flutter = (loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap)['flutter'] as YamlMap;
    final windowsOnlyDir = (flutter['assets'] as YamlList).whereType<YamlMap>().singleWhere(
      (entry) => entry['path'] == 'assets/fonts/',
    );
    expect(List<String>.from(windowsOnlyDir['platforms'] as YamlList), ['windows']);

    // fonts 段不支持按平台声明，写进去就会进所有平台的包
    final families = (flutter['fonts'] as YamlList).map((family) => (family as YamlMap)['family']);
    expect(families, isNot(contains(CjkFontLoader.fontFamily)));
    final staticFontFiles = (flutter['fonts'] as YamlList)
        .expand((family) => (family as YamlMap)['fonts'] as YamlList)
        .map((font) => (font as YamlMap)['asset']);
    for (final file in CjkFontLoader.assets) {
      expect(File(file).existsSync(), isTrue, reason: file);
      expect(File(file).parent.path, 'assets/fonts', reason: '$file 要直接放在 assets/fonts/ 下（目录声明不含子目录）');
      expect(staticFontFiles, isNot(contains(file)));
    }
  });
}
