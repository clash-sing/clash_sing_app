import 'package:flutter/services.dart';
import 'package:yaml/yaml.dart';

class PubspecReader {
  PubspecReader._();
  static final _instance = PubspecReader._();
  factory PubspecReader() => _instance;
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
  String get repository {
    return _pubspec?['repository']?.toString() ?? '';
  }
  String get homepage {
    return _pubspec?['homepage']?.toString() ?? '';
  }

}