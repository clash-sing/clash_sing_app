import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

class RuleRegistry {
  static const String domain = "domain";
  static const String domainSuffix = "domain_suffix";
  static const String domainKeyword = "domain_keyword";
  static const String domainRegex = "domain_regex";
  static const String packageName = "package_name";
  static const String ipCidr = "ip_cidr";
  static const String sourceIpCidr = "source_ip_cidr";
  static const String port = "port";
  static const String portRange = "port_range";
  static const String sourcePort = "source_port";
  static const String sourcePortRange = "source_port_range";

  static const Map<String, RuleConfig> rules = {
    domain: RuleConfig(
      name: domain,
      example: 'www.example.com',
      regex: r'^([a-zA-Z0-9]([a-zA-Z0-9\-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$',
    ),
    domainSuffix: RuleConfig(name: domainSuffix, example: '.example.com'),
    domainKeyword: RuleConfig(name: domainKeyword, example: 'example'),
    domainRegex: RuleConfig(name: domainRegex, example: '^stun\\..+'),
    packageName: RuleConfig(name: packageName, example: 'com.android.vending'),
    ipCidr: RuleConfig(
      name: ipCidr,
      example: '10.0.0.0/8',
      regex:
          r'^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)(\/([0-9]|[1-2][0-9]|3[0-2]))?$',
    ),
    sourceIpCidr: RuleConfig(
      name: sourceIpCidr,
      example: '192.168.1.0/24',
      regex:
          r'^((25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)(\/([0-9]|[1-2][0-9]|3[0-2]))?$',
    ),
    port: RuleConfig(
      name: port,
      type: RuleInputType.number,
      example: '8080',
      regex:
          r'^(?:[1-9]|[1-9][0-9]{1,3}|[1-5][0-9]{4}|6[0-4][0-9]{3}|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5])$',
    ),
    portRange: RuleConfig(name: portRange, example: '1000:2000'),
    sourcePort: RuleConfig(
      name: sourcePort,
      type: RuleInputType.number,
      example: '12345',
      regex:
          r'^(?:[1-9]|[1-9][0-9]{1,3}|[1-5][0-9]{4}|6[0-4][0-9]{3}|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5])$',
    ),
    sourcePortRange: RuleConfig(name: sourcePortRange, example: '1000:2000'),
  };
}

class RuleConfig {
  final String name;
  final RuleInputType type;
  final String? example;
  final String? regex;

  const RuleConfig({required this.name, this.type = RuleInputType.text, this.example, this.regex});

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
