import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:flutter/foundation.dart';

/// 是不是按程序匹配的规则（进程名、进程路径）。
bool isProcessRule(String type) => type == RuleRegistry.processName || type == RuleRegistry.processPath;

/// 保存前整理按程序匹配的规则值：去掉一对英文双引号（Windows 的「复制文件地址」会带上）；
/// Windows 上进程名没写 `.exe` 时补上，内核比对的文件名是带扩展名的；
/// macOS / Linux 上去掉反斜杠转义：从终端复制的路径把空格、括号写成「反斜杠加字符」，真实路径里没有这个反斜杠。
String tidyProcessRule(String type, String text) {
  var value = text;
  if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
    value = value.substring(1, value.length - 1).trim();
  }
  final windows = defaultTargetPlatform == TargetPlatform.windows;
  // Windows 上反斜杠是路径分隔符，不动
  if (!windows) value = value.replaceAllMapped(RegExp(r'\\(\W)'), (m) => m[1]!);
  final addExe =
      type == RuleRegistry.processName &&
      windows &&
      value.isNotEmpty &&
      !value.toLowerCase().endsWith('.exe');
  return addExe ? '$value.exe' : value;
}

/// 把进程名、进程路径写成内核 `process_path_regex` 的正则。
///
/// 内核的 `process_name`、`process_path` 逐字比较，大小写不同就不命中，也不报错；
/// Windows 的文件名不分大小写。正则匹配的是程序的完整路径：进程名只和最后一段整个比，
/// 进程路径的两种斜杠都匹配。
String processRuleRegex(String type, String value) {
  if (type == RuleRegistry.processName) return '(?i)(^|[\\\\/])${RegExp.escape(value)}\$';
  return '(?i)^${value.split(RegExp(r'[\\/]')).map(RegExp.escape).join(r'[\\/]')}\$';
}
