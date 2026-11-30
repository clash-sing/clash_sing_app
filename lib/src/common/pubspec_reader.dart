import 'package:flutter/services.dart';
import 'package:yaml/yaml.dart';

class PubspecReader {
  PubspecReader._();
  static final _instance = PubspecReader._();
  factory PubspecReader() => _instance;

  /// 仅用于单元测试:注入已解析的 pubspec 内容,绕过 rootBundle 资产加载。
  PubspecReader.forTest(YamlMap? pubspec) : _pubspec = pubspec;

  YamlMap? _pubspec;
  bool get isInit => _pubspec != null;

  Future<void> init() async {
    if (_pubspec == null) {
      final contents = await rootBundle.loadString('pubspec.yaml');
      _pubspec = loadYaml(contents) as YamlMap;
    }
  }

  // 读取版本
  String get version {
    return _pubspec?['version']?.toString().split('+').first ?? '';
  }

  /// 构建号:version `+` 后段转 int(如 `2.1.0+82` → 82);
  /// 缺 `+N`、非法数字或未初始化时兜底 0。
  int get buildNumber {
    final parts = _pubspec?['version']?.toString().split('+');
    if (parts == null || parts.length < 2) return 0;
    return int.tryParse(parts[1]) ?? 0;
  }
  String get repository {
    return _pubspec?['repository']?.toString() ?? '';
  }
  String get homepage {
    return _pubspec?['homepage']?.toString() ?? '';
  }

}