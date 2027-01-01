import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

class RuleRegistry {
  static const String domain = "domain";
  static const String domainSuffix = "domain_suffix";
  static const String domainKeyword = "domain_keyword";
  static const String domainRegex = "domain_regex";
  static const String packageName = "package_name";
  static const String processName = "process_name";
  static const String processPath = "process_path";
  static const String ipCidr = "ip_cidr";
  static const String sourceIpCidr = "source_ip_cidr";
  static const String port = "port";
  static const String portRange = "port_range";
  static const String sourcePort = "source_port";
  static const String sourcePortRange = "source_port_range";

  static const _port =
      '(?:[1-9]|[1-9][0-9]{1,3}|[1-5][0-9]{4}|6[0-4][0-9]{3}|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5])';
  static const _range = '^($_port:$_port?|:$_port)\$';

  /// 域名的一部分：不含空格、逗号、顿号、斜杠、冒号和星号。一次填几个域名、填的是网址或通配写法，都不会命中。
  static const _domainPart = r'^[^\s,，、/:*]+$';

  /// 当前平台「添加规则」能选的类型：Windows / Linux 上是进程名和进程路径，没有包名；
  /// macOS 采用 App Sandbox 网络扩展，无法按进程匹配，因此不提供进程规则；移动端提供包名。
  /// 已经加过的规则不管哪种类型都照常显示，见 [rules]。
  static List<RuleConfig> get selectable => [
    for (final rule in rules.values)
      if (switch (rule.name) {
        packageName => !isDesktopPlatform,
        processName || processPath => isDesktopPlatform && defaultTargetPlatform != TargetPlatform.macOS,
        _ => true,
      })
        rule,
  ];

  static const Map<String, RuleConfig> rules = {
    domain: RuleConfig(
      name: domain,
      example: 'www.example.com',
      regex: r'^([a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$',
    ),
    domainSuffix: RuleConfig(name: domainSuffix, example: 'example.com', regex: _domainPart),
    domainKeyword: RuleConfig(name: domainKeyword, example: 'example', regex: _domainPart),
    domainRegex: RuleConfig(name: domainRegex, example: '^stun\\..+'),
    packageName: RuleConfig(name: packageName, example: 'com.android.vending'),
    // macOS 的 `.app` 是文件夹，不是程序文件，写了不会命中
    processName: RuleConfig(
      name: processName,
      example: 'example',
      windowsExample: 'chrome.exe',
      regex: r'^[^\\/]+$(?<!\.app)',
      windowsRegex: r'^[^\\/:*?"<>|]+$',
    ),
    // 要写到程序文件为止，文件夹不会命中。Windows 上是盘符路径或网络共享路径。
    // 不支持通配符
    processPath: RuleConfig(
      name: processPath,
      example: '/Applications/Example.app/Contents/MacOS/Example',
      windowsExample: r'C:\Program Files\Example\example.exe',
      regex: r'^/.*[^/]$(?<!\.app)',
      windowsRegex: r'^([a-zA-Z]:[\\/]|\\\\[^\\/]+\\[^\\/]+\\)[^:*?"<>|]*[^\\/:*?"<>|]\.[eE][xX][eE]$',
    ),
    ipCidr: RuleConfig(
      name: ipCidr,
      example: '10.0.0.0/8',
      regex: r'^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)(\/([0-9]|[1-2][0-9]|3[0-2]))?$',
    ),
    sourceIpCidr: RuleConfig(
      name: sourceIpCidr,
      example: '192.168.1.0/24',
      regex: r'^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)(\/([0-9]|[1-2][0-9]|3[0-2]))?$',
    ),
    port: RuleConfig(
      name: port,
      type: RuleInputType.number,
      example: '8080',
      regex: '^$_port\$',
    ),
    // 可以只写一头。写错时内核拒收整份配置
    portRange: RuleConfig(name: portRange, example: '1000:2000', regex: _range),
    sourcePort: RuleConfig(
      name: sourcePort,
      type: RuleInputType.number,
      example: '12345',
      regex: '^$_port\$',
    ),
    sourcePortRange: RuleConfig(name: sourcePortRange, example: '1000:2000', regex: _range),
  };
}

class RuleConfig {
  final String name;
  final RuleInputType type;
  final String? _example;
  final String? _windowsExample;
  final String? _regex;
  final String? _windowsRegex;

  const RuleConfig({
    required this.name,
    this.type = RuleInputType.text,
    this._example,
    this._windowsExample,
    this._regex,
    this._windowsRegex,
  });

  static bool get _windows => defaultTargetPlatform == TargetPlatform.windows;

  /// 输入框里的例子。Windows 上写法不同的另给一份。
  String? get example => _windows ? _windowsExample ?? _example : _example;

  /// 格式检查。Windows 上写法不同的另给一份。
  String? get regex => _windows ? _windowsRegex ?? _regex : _regex;

  /// 别的语言里能用、内核（Go 的 regexp）不支持的正则写法：前后断言、原子组、注释，
  static final _groupRefusedByCore = RegExp(r'\(\?(?:[=!>#]|<[=!])');

  /// 和反向引用、它不认得的 `\字母`（如 `\u0041`，在方括号里也不认得）。
  static final _escapeRefusedByCore = RegExp(r'\\(?![abfnrtvdDsSwWBAzCQEpPx])[A-Za-z1-9]');

  /// [value] 的格式对不对。写错的正则内核编译不了，会拒收整份配置。
  bool accepts(String value) {
    final regex = this.regex;
    if (regex != null) return RegExp(regex).hasMatch(value);
    if (name != RuleRegistry.domainRegex) return true;
    // 转义的标点不是写法，先去掉再找；方括号里的括号也不是
    final bare = value.replaceAll(RegExp(r'\\[^A-Za-z0-9]'), '');
    if (_escapeRefusedByCore.hasMatch(bare)) return false;
    if (_groupRefusedByCore.hasMatch(bare.replaceAll(RegExp(r'\[\^?\]?[^\]]*\]'), ''))) return false;
    // `(?i)`、`(?P<a>…)` 这类写法只有内核认得，这里编译不了，不检查
    if (value.contains('(?')) return true;
    // `\x{4e00}` 也只有内核认得，换成这里认得的 `\u4e00`，其余部分照样检查（范围的两头谁大谁小也照旧）；
    // `\\x{4e00}` 是转义的反斜杠，不换。四位写不下的（表情这类）都当成最大的那个
    final plain = value.replaceAllMapped(RegExp(r'(\\\\)|\\x\{([0-9A-Fa-f]+)\}'), (m) {
      if (m[1] != null) return m[1]!;
      final hex = m[2]!.replaceFirst(RegExp('^0+'), '');
      return '\\u${hex.length > 4 ? 'ffff' : hex.padLeft(4, '0')}';
    });
    try {
      RegExp(plain);
      return true;
    } on FormatException {
      return false;
    }
  }

  String getLabel(BuildContext context) {
    switch (name) {
      case RuleRegistry.domain:
        return S.of(context).ruleLabelDomain;
      case RuleRegistry.domainSuffix:
        return S.of(context).ruleLabelDomainSuffix;
      case RuleRegistry.domainKeyword:
        return S.of(context).ruleLabelDomainKeyword;
      case RuleRegistry.domainRegex:
        return S.of(context).ruleLabelDomainRegex;
      case RuleRegistry.packageName:
        return S.of(context).ruleLabelPackageName;
      case RuleRegistry.processName:
        return S.of(context).ruleLabelProcessName;
      case RuleRegistry.processPath:
        return S.of(context).ruleLabelProcessPath;
      case RuleRegistry.ipCidr:
        return S.of(context).ruleLabelIpCidr;
      case RuleRegistry.sourceIpCidr:
        return S.of(context).ruleLabelSourceIpCidr;
      case RuleRegistry.port:
        return S.of(context).ruleLabelPort;
      case RuleRegistry.portRange:
        return S.of(context).ruleLabelPortRange;
      case RuleRegistry.sourcePort:
        return S.of(context).ruleLabelSourcePort;
      case RuleRegistry.sourcePortRange:
        return S.of(context).ruleLabelSourcePortRange;
      default:
        return name;
    }
  }

  String getDesc(BuildContext context) {
    switch (name) {
      case RuleRegistry.domain:
        return S.of(context).ruleDescDomain;
      case RuleRegistry.domainSuffix:
        return S.of(context).ruleDescDomainSuffix;
      case RuleRegistry.domainKeyword:
        return S.of(context).ruleDescDomainKeyword;
      case RuleRegistry.domainRegex:
        return S.of(context).ruleDescDomainRegex;
      case RuleRegistry.packageName:
        return S.of(context).ruleDescPackageName;
      case RuleRegistry.processName:
        return S.of(context).ruleDescProcessName;
      case RuleRegistry.processPath:
        return S.of(context).ruleDescProcessPath;
      case RuleRegistry.ipCidr:
        return S.of(context).ruleDescIpCidr;
      case RuleRegistry.sourceIpCidr:
        return S.of(context).ruleDescSourceIpCidr;
      case RuleRegistry.port:
        return S.of(context).ruleDescPort;
      case RuleRegistry.portRange:
        return S.of(context).ruleDescPortRange;
      case RuleRegistry.sourcePort:
        return S.of(context).ruleDescSourcePort;
      case RuleRegistry.sourcePortRange:
        return S.of(context).ruleDescSourcePortRange;
      default:
        return '';
    }
  }
}

enum RuleInputType { text, number, boolean }
