import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/utils/process_rule.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// 内核用 Go 的 regexp 解析，`(?i)` 写在最前面；Dart 不认这个写法，测试里换成参数。
bool _matches(String type, String value, String path) {
  final regex = processRuleRegex(type, value);
  expect(regex, startsWith('(?i)'));
  return RegExp(regex.substring(4), caseSensitive: false).hasMatch(path);
}

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('进程名：不分大小写，只和路径的最后一段整个比', () {
    bool name(String value, String path) => _matches('process_name', value, path);
    expect(name('Curl.exe', r'C:\Windows\System32\curl.exe'), isTrue);
    expect(name('example', '/usr/local/bin/example'), isTrue);
    expect(name('示例 (x86)+[1].exe', r'D:\示例 (x86)+[1].exe'), isTrue);
    expect(name('Tool.exe', r'C:\Tools\MyTool.exe'), isFalse);
    expect(name('tool.exe', r'C:\tool.exe\other.exe'), isFalse);
    expect(name('a.b.exe', r'C:\axb.exe'), isFalse);
    expect(name('a+b.exe', r'C:\aab.exe'), isFalse);
  });

  test('进程路径：不分大小写，两种斜杠都行，整个路径都要对上', () {
    bool path(String value, String actual) => _matches('process_path', value, actual);
    const actual = r'C:\Program Files (x86)\Example\Tool.exe';
    expect(path(actual, actual), isTrue);
    expect(path(r'c:\program files (x86)\example\tool.exe', actual), isTrue);
    expect(path('C:/Program Files (x86)/Example/Tool.exe', actual), isTrue);
    expect(path(r'\\server\share\Tool.exe', r'\\server\share\tool.exe'), isTrue);
    expect(path('/Applications/Example.app/Contents/MacOS/Example', '/Applications/Example.app/Contents/MacOS/Example'), isTrue);
    expect(path(r'C:\Program Files (x86)\Tool.exe', actual), isFalse);
    expect(path(r'C:\Tool.exe', r'C:\Tool.exe.bak'), isFalse);
  });

  test('保存前整理：去成对的引号；Windows 上进程名不以 .exe 结尾时补上', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(tidyProcessRule('process_name', 'example'), 'example.exe');
    expect(tidyProcessRule('process_name', '"example"'), 'example.exe');
    // 名字里带点的不算写了扩展名
    expect(tidyProcessRule('process_name', 'python3.11'), 'python3.11.exe');
    expect(tidyProcessRule('process_name', 'Example.EXE'), 'Example.EXE');
    expect(tidyProcessRule('process_name', '""'), '');
    expect(tidyProcessRule('process_path', r'"C:\Tools\a b.exe"'), r'C:\Tools\a b.exe');
    expect(tidyProcessRule('process_path', r'C:\Tools\example'), r'C:\Tools\example');
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(tidyProcessRule('process_name', 'example'), 'example');
  });

  test('保存前整理：macOS / Linux 上去掉终端的反斜杠转义；Windows 上反斜杠是分隔符，不动', () {
    const escaped = r'/Applications/Google\ Chrome.app/Contents/MacOS/Google\ Chrome';
    const actual = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
    for (final p in [TargetPlatform.macOS, TargetPlatform.linux]) {
      debugDefaultTargetPlatformOverride = p;
      final path = tidyProcessRule('process_path', escaped);
      expect(path, actual);
      expect(_matches('process_path', path, actual), isTrue);
      expect(tidyProcessRule('process_path', r'/opt/a\ \(x86\)/b\&c'), '/opt/a (x86)/b&c');
      final name = tidyProcessRule('process_name', r'Google\ Chrome');
      expect(name, 'Google Chrome');
      expect(_matches('process_name', name, actual), isTrue);
      // 反斜杠后面是字母数字的不是转义：不变，进程名仍然格式不对
      expect(tidyProcessRule('process_name', r'Tools\a'), r'Tools\a');
      expect(RegExp(RuleRegistry.rules['process_name']!.regex!).hasMatch(r'Tools\a'), isFalse);
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(tidyProcessRule('process_path', r'C:\(x86)\a.exe'), r'C:\(x86)\a.exe');
    expect(tidyProcessRule('process_name', r'Tools\(x86).exe'), r'Tools\(x86).exe');
  });

  test('格式：进程名里不能有斜杠；进程路径要是当前系统的完整路径，不能是文件夹', () {
    bool ok(String type, String value) => RegExp(RuleRegistry.rules[type]!.regex!).hasMatch(value);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(ok('process_name', 'example.exe'), isTrue);
    expect(ok('process_name', r'C:\Tools\example.exe'), isFalse);
    expect(ok('process_name', 'Tools/example.exe'), isFalse);
    // 不支持通配符；Windows 的文件名里也不会有这些字符
    expect(ok('process_name', 'chrome*.exe'), isFalse);
    for (final good in [r'C:\Tools\a.exe', r'C:\a.EXE', 'C:/Tools/a.exe', r'C:\Tools/a.exe', r'\\server\share\a.exe']) {
      expect(ok('process_path', good), isTrue, reason: good);
    }
    for (final bad in [r'C:\Tools\*.exe', 'a.exe', r'Tools\a.exe', '/Applications/Example', 'C:\\Tools\\', r'C:\Tools', 'C:a.exe']) {
      expect(ok('process_path', bad), isFalse, reason: bad);
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(ok('process_name', 'Example'), isTrue);
    expect(ok('process_name', 'Example.app'), isFalse);
    expect(ok('process_path', '/usr/bin/example'), isTrue);
    for (final bad in [r'C:\Tools\a.exe', 'usr/bin/example', '/Applications/', '/Applications/Example.app']) {
      expect(ok('process_path', bad), isFalse, reason: bad);
    }
  });

  test('添加规则能选的类型：Windows / Linux 是进程名和进程路径；macOS 不提供进程或包名规则；移动端是包名', () {
    List<String> types() => [for (final r in RuleRegistry.selectable) r.name];
    for (final p in [TargetPlatform.windows, TargetPlatform.linux]) {
      debugDefaultTargetPlatformOverride = p;
      expect(types(), containsAll(['process_name', 'process_path']));
      expect(types(), isNot(contains('package_name')));
    }
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(types(), isNot(contains('package_name')));
    expect(types(), isNot(contains('process_name')));
    expect(types(), isNot(contains('process_path')));

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(types(), contains('package_name'));
    expect(types(), isNot(contains('process_name')));
    expect(types(), isNot(contains('process_path')));
  });
}
