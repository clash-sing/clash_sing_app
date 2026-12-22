import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/user_rule_item.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:flutter/foundation.dart' show ValueSetter;

/// 去向写成什么字：直连、阻断、代理，指定了代理组的写组名。
/// 指定的组订阅里没有了，实际走默认代理组，写「代理」。
String shownRuleTarget(S l10n, String target, RuleGroups? groups) {
  final group = ruleTargetGroup(target);
  if (group == null) return ruleTargetLabel(l10n, target);
  return isRuleGroupMissing(target, groups) ? ruleTargetLabel(l10n, 'match') : displayNodeName(group);
}

/// 规则指定的代理组订阅里没有了。配置还没读到时不算。
bool isRuleGroupMissing(String target, RuleGroups? groups) {
  final group = ruleTargetGroup(target);
  return group != null && groups != null && !groups.contains(group);
}

/// 选去向的菜单：直连、阻断、代理；有几个代理组可选时，「代理」是一组。
List<ContextMenuItem> ruleTargetItems(
  S l10n, {
  required RuleGroups? groups,
  required String current,
  required ValueSetter<String> onSelect,
}) {
  // 组没有了的规则现在走的是默认代理组
  final now = isRuleGroupMissing(current, groups)
      ? 'match'
      : current.toLowerCase() == 'block'
      ? 'reject'
      : current;
  ContextMenuItem item(String target, String label, {String? header}) => ContextMenuItem(
    label: label,
    header: header,
    checked: now == target,
    onSelected: () {
      if (target != current) onSelect(target);
    },
  );
  final others = groups?.others ?? const <String>[];
  return [
    item('direct', l10n.direct),
    item('reject', l10n.block),
    if (groups == null || others.isEmpty)
      item('match', l10n.ruleTargetProxy)
    else ...[
      item('match', l10n.ruleGroupDefault(displayNodeName(groups.defaultGroup)), header: l10n.ruleTargetProxy),
      for (final tag in others) item(proxyRuleTarget(tag), displayNodeName(tag)),
    ],
  ];
}
