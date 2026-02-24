

class RuleRegistry {
  static const String domain = "domain";
  static const String domainSuffix = "domain_suffix";
  static const String domainKeyword = "domain_keyword";
  static const String domainRegex = "domain_regex";
  static const String destPort = "port";
  static const String destPortRange = "port_range";

  static const Map<String, RuleConfig> rules = {
    domain: RuleConfig(
      name: domain,
      label: "Domain",
      example: "example.com",
      description: "The domain to match against",
      // regex: r'^[a-zA-Z0-9][a-zA-Z0-9-]{1,61}[a-zA-Z0-9](?:\.[a-zA-Z]{2,})+$',
      regex: r'^(?=.{1,253}$)(?:([a-zA-Z0-9]|[a-zA-Z0-9][a-zA-Z0-9\-]*[a-zA-Z0-9])\.)*[a-zA-Z0-9][a-zA-Z0-9\-]*[a-zA-Z0-9]\.[a-zA-Z]{2,}$|^(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$',    ),
    domainSuffix: RuleConfig(
      name: domainSuffix,
      label: "Domain Suffix",
      example: ".example.com",
      description: "The domain suffix to match against",
    ),
    domainKeyword: RuleConfig(
      name: domainKeyword,
      label: "Domain Keyword",
      example: "example",
      description: "The domain keyword to match against",
    ),
    domainRegex: RuleConfig(
      name: domainRegex,
      label: "Domain Regex",
      example: "example\\.com",
      description: "The domain regex to match against",
    ),
    destPort: RuleConfig(
      name: destPort,
      label: "Destination Port",
      type: RuleInputType.number,
      example: "8080",
      description: "The destination port to match against",
      regex: r'^(?:[1-9]|[1-9][0-9]{1,3}|[1-5][0-9]{4}|6[0-4][0-9]{3}|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5])$',    ),
    destPortRange: RuleConfig(
      name: destPortRange,
      label: "Destination Port Range",
      example: "1000:2000",
      description: "The destination port to match against",
    ),

  };
}

class RuleConfig {
  final String name;
  final String label;
  final RuleInputType type;
  final String? example;
  final String? description;
  final String? regex;

  const RuleConfig({
    required this.name,
    required this.label,
    this.type = RuleInputType.text,
    this.example,
    this.description,
    this.regex,
  });
}


enum RuleInputType {
  text,
  number,
  boolean
}