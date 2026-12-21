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

  /// 当前平台「添加规则」能选的类型：电脑上是进程名和进程路径，没有包名；别的平台反过来。
  /// 已经加过的规则不管哪种类型都照常显示，见 [rules]。
  static List<RuleConfig> get selectable => [
    for (final rule in rules.values)
      if (switch (rule.name) {
        packageName => !isDesktopPlatform,
        processName || processPath => isDesktopPlatform,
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
    domainSuffix: RuleConfig(name: domainSuffix, example: 'example.com'),
    domainKeyword: RuleConfig(name: domainKeyword, example: 'example'),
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
      regex: r'^(?:[1-9]|[1-9][0-9]{1,3}|[1-5][0-9]{4}|6[0-4][0-9]{3}|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5])$',
    ),
    portRange: RuleConfig(name: portRange, example: '1000:2000'),
    sourcePort: RuleConfig(
      name: sourcePort,
      type: RuleInputType.number,
      example: '12345',
      regex: r'^(?:[1-9]|[1-9][0-9]{1,3}|[1-5][0-9]{4}|6[0-4][0-9]{3}|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5])$',
    ),
    sourcePortRange: RuleConfig(name: sourcePortRange, example: '1000:2000'),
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
