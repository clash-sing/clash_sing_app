import 'package:material_ui/material_ui.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class OriginalRuleItem extends StatelessWidget {
  const OriginalRuleItem({required this.routeRule, super.key});
  final RouteRule routeRule;

  @override
  Widget build(BuildContext context) {
    final List<Widget> children = [];
    if (routeRule.domain?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: routeRule.domain!.join(', '),
          ruleType: 'domain'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }
    if (routeRule.domainSuffix?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: routeRule.domainSuffix!.join(', '),
          ruleType: 'domain_suffix'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }
    if (routeRule.domainKeyword?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: routeRule.domainKeyword!.join(', '),
          ruleType: 'domain_keyword'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }
    if (routeRule.domainRegex?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: routeRule.domainRegex!.join(', '),
          ruleType: 'domain_regex'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }
    if (routeRule.sourceIpCidr?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: routeRule.sourceIpCidr!.join(', '),
          ruleType: 'source_ip_cidr'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }

    // TODO: 添加规则："source_ip_is_private": false,

    if (routeRule.ipCidr?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: routeRule.ipCidr!.join(', '),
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

    if (routeRule.processName?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: routeRule.processName!.join(', '),
          ruleType: 'process_name'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }

    if (routeRule.packageName?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: routeRule.packageName!.join(', '),
          ruleType: 'package_name'.toUpperCase(),
          outbound: routeRule.outbound!,
          context: context,
        ),
      );
    }

    if (routeRule.ruleSet?.isNotEmpty == true) {
      children.add(
        _buildRule(
          rule: routeRule.ruleSet!.join(', '),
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
