import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/utils/process_rule.dart';
import 'package:flutter/foundation.dart';

/// Android 包名：域名倒过来写。`com.cn` 这样的公共后缀不算，`.edu.cn` 这样结尾的是域名。
final _package = RegExp(r'^(com|org|net)\.(\w{4,}|\w+(\.\w+)+)$(?<!\.(com|org|net|edu|gov)\.cn)');

/// 别的包名：常见后缀开头、至少三段，或者后面有一段是 android。最后一段是常见域名后缀的是域名
/// （`tv.example.com`、`developer.android.com`），`.android.app` 结尾的除外。
final _otherPackage = RegExp(
  r'^((cn|ai|tv|us|me|io|jp|kr|de|ru)(\.\w+){2,}|(\w+\.)+android(\.\w+)*)$'
  r'(?<!\.(com|org|net|edu|gov|cn|hk|tw|sg|jp|kr|us|uk|de|ru|me|tv|io|co|cc|ai|(?<!\.android\.)app|dev|top|xyz|vip|info|site))',
);
final _drive = RegExp(r'^([a-zA-Z]:[\\/]|\\\\)');
final _exe = RegExp(r'^[^\\/]+\.exe$', caseSensitive: false);

/// 从填写的内容认出规则类型，以及存下来的值；认不出是 null。
///
/// 只认写法本身就分得清的几种。域名按后缀匹配（子域名一起算），网址、通配写法只取域名。
/// 来源地址、来源端口和正则写法上看不出来，要自己选。
({String type, String value})? guessRule(String text) {
  final raw = text.trim();
  bool fits(String type, String value) => RegExp(RuleRegistry.rules[type]!.regex!).hasMatch(value);

  if (isDesktopPlatform) {
    if (defaultTargetPlatform != TargetPlatform.macOS) {
      final windows = defaultTargetPlatform == TargetPlatform.windows;
      final program = tidyProcessRule(RuleRegistry.processPath, raw);
      if (program.startsWith(windows ? _drive : '/')) return (type: RuleRegistry.processPath, value: program);
      if (windows && _exe.hasMatch(program)) return (type: RuleRegistry.processName, value: program);
    }
  } else if (_package.hasMatch(raw) || _otherPackage.hasMatch(raw)) {
    return (type: RuleRegistry.packageName, value: raw);
  }

  if (fits(RuleRegistry.ipCidr, raw)) return (type: RuleRegistry.ipCidr, value: raw);
  if (fits(RuleRegistry.port, raw)) return (type: RuleRegistry.port, value: raw);
  // 端口范围的两段之间是冒号或连字符，内核只认冒号
  final range = raw.replaceFirst('-', ':');
  if (fits(RuleRegistry.portRange, range)) return (type: RuleRegistry.portRange, value: range);
  // 地址带着端口：只取地址
  final address = RegExp(r'^([\d.]+):\d+$').firstMatch(raw)?[1];
  if (address != null && fits(RuleRegistry.ipCidr, address)) return (type: RuleRegistry.ipCidr, value: address);
  // 一个字母都没有：地址或端口写到一半、超出了范围，或者一次填了几个。网段后面带着别的内容也认不出
  if (raw.isEmpty || RegExp(r'^[\d\W]+$|^[\d.]+/\d').hasMatch(raw)) return null;

  final suffix = RegExp(r'^[*+]?\.([\w.-]+)$').firstMatch(raw)?[1];
  if (suffix != null) return (type: RuleRegistry.domainSuffix, value: suffix.toLowerCase());
  // 日志里的域名末尾带点，内核比对的域名不带
  final host = (Uri.tryParse(raw.contains('://') ? raw : 'https://$raw')?.host ?? '').replaceFirst(RegExp(r'\.$'), '');
  if (fits(RuleRegistry.domain, host)) return (type: RuleRegistry.domainSuffix, value: host);
  if (fits(RuleRegistry.ipCidr, host)) return (type: RuleRegistry.ipCidr, value: host);
  if (RegExp(r'^[\w.-]+$').hasMatch(raw)) return (type: RuleRegistry.domainKeyword, value: raw.toLowerCase());
  return null;
}
