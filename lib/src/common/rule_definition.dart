

class RuleRegistry {
  static const String domain = "domain";
  static const String domainSuffix = "domain_suffix";
  static const String domainKeyword = "domain_keyword";
  static const String domainRegex = "domain_regex";
  static const String destPort = "port";
  static const String destPortRange = "port_range";

  static const Map<String, RuleInputConfig> rules = {
    domain: RuleInputConfig(
      id: domain,
      label: "Domain",
      placeholder: "example.com",
      description: "The domain to match against",
      defaultValue: "example.com",
      // regex: r'^[a-zA-Z0-9][a-zA-Z0-9-]{1,61}[a-zA-Z0-9](?:\.[a-zA-Z]{2,})+$',
      regex: r'^(?=.{1,253}$)(([a-zA-Z0-9]|[a-zA-Z0-9][a-zA-Z0-9\\-]*[a-zA-Z9])\\.)+[a-zA-Z]{2,}|(\\d{1,3}\\.){3}\\d{1,3}$',
    ),
    domainSuffix: RuleInputConfig(
      id: domainSuffix,
      label: "Domain Suffix",
      placeholder: ".example.com",
      description: "The domain suffix to match against",
    ),
    domainKeyword: RuleInputConfig(
      id: domainKeyword,
      label: "Domain Keyword",
      placeholder: "example",
      description: "The domain keyword to match against",
    ),
    domainRegex: RuleInputConfig(
      id: domainRegex,
      label: "Domain Regex",
      placeholder: "example\\.com",
      description: "The domain regex to match against",
    ),
    destPort: RuleInputConfig(
      id: destPort,
      label: "Destination Port",
      type: RuleInputType.number,
      placeholder: "8080",
      description: "The destination port to match against",
      regex: r'^(?:[1-9]|[1-9][0-9]{1,3}|[1-5][0-9]{4}|6[0-4][0-9]{3}|65[0-4][0-9]{2}|655[0-2][0-9]|6553[0-5])$',    ),
    destPortRange: RuleInputConfig(
      id: destPortRange,
      label: "Destination Port Range",
      placeholder: "1000:2000",
      description: "The destination port to match against",
    ),

  };
}

class RuleInputConfig {
  final String id;
  final String label;
  final RuleInputType type;
  final String? placeholder;
  final String? description;
  final String? defaultValue;
  final String? regex;
  final String? errorMessage;

  const RuleInputConfig({
    required this.id,
    required this.label,
    this.type = RuleInputType.text,
    this.placeholder,
    this.description,
    this.defaultValue,
    this.regex,
    this.errorMessage,

  });
}


enum RuleInputType {
  text,
  number,
  boolean
}