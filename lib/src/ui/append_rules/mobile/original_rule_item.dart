import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:material_ui/material_ui.dart';

/// 生成的 Rule 中列表型字段建模为 Object?（可为 List），展示前统一转字符串列表
List<String>? _strList(Object? value) =>
    value is List ? value.map((e) => e.toString()).toList() : null;

class OriginalRuleItem extends StatelessWidget {
  const OriginalRuleItem({required this.routeRule, super.key});
  final Rule routeRule;

  @override
  Widget build(BuildContext context) {
    final domain = _strList(routeRule.domain);
    final domainSuffix = _strList(routeRule.domainSuffix);
    final domainKeyword = _strList(routeRule.domainKeyword);
    final domainRegex = _strList(routeRule.domainRegex);
    final sourceIpCidr = _strList(routeRule.sourceIpCidr);
    final ipCidr = _strList(routeRule.ipCidr);
    final processName = _strList(routeRule.processName);
    final packageName = _strList(routeRule.packageName);
    final ruleSet = _strList(routeRule.ruleSet);

    final List<Widget> children = [];
    if (domain?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: domain!.join(', '),
          ruleType: 'domain'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }
    if (domainSuffix?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: domainSuffix!.join(', '),
          ruleType: 'domain_suffix'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }
    if (domainKeyword?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: domainKeyword!.join(', '),
          ruleType: 'domain_keyword'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }
    if (domainRegex?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: domainRegex!.join(', '),
          ruleType: 'domain_regex'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }
    if (sourceIpCidr?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: sourceIpCidr!.join(', '),
          ruleType: 'source_ip_cidr'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }

    // TODO: 添加规则："source_ip_is_private": false,

    if (ipCidr?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: ipCidr!.join(', '),
          ruleType: 'ip_cidr'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }

    if (routeRule.ipIsPrivate != null) {
      children.add(
        _buildRule(
          rule: routeRule.ipIsPrivate.toString(),
          ruleType: 'ip_is_private'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }

    if (processName?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: processName!.join(', '),
          ruleType: 'process_name'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }

    if (packageName?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: packageName!.join(', '),
          ruleType: 'package_name'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }

    if (ruleSet?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: ruleSet!.join(', '),
          ruleType: 'rule_set'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }

    if (children.isEmpty) {
      return const SizedBox.shrink();
    } else {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: children,
        ),
      );
    }
  }

  Widget _buildRule({
    required String rule,
    required String ruleType,
    required String outbound,
    required BuildContext context,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(rule, style: Theme.of(context).textTheme.bodyLarge),
        Row(
          children: [
            Text(ruleType, style: TextStyle(color: Theme.of(context).disabledColor)),
            SizedBox(width: 8),
            Text(outbound),
          ],
        ),
      ],
    );
  }
}
