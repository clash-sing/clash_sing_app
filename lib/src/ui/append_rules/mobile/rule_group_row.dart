import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:material_ui/material_ui.dart';

/// 去向是「代理」时的「代理组」一行：右边写现在走哪个组，点它换一个。
class RuleGroupRow extends StatelessWidget {
  const RuleGroupRow({
    super.key,
    required this.groups,
    required this.group,
    required this.radius,
    required this.onSelect,
  });

  final RuleGroups groups;

  /// 规则指定的组；null 是默认代理组。订阅里没有这个组时，实际走的也是默认代理组。
  final String? group;
  final BorderRadius radius;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final selected = groups.others.contains(group) ? group : null;
    final defaultLabel = l10n.ruleGroupDefault(displayNodeName(groups.defaultGroup));
    final value = selected == null ? defaultLabel : displayNodeName(selected);
    return Tile(
      key: const ValueKey('rule-group'),
      radius: radius,
      minHeight: 48,
      padding: const EdgeInsets.fromLTRB(18, 10, 12, 10),
      semanticLabel: '${l10n.proxyGroup}, $value',
      onTap: () async {
        final picked = await showChoiceSheet<String?>(
          context,
          title: l10n.proxyGroup,
          options: [
            (null, defaultLabel),
            for (final tag in groups.others) (tag, displayNodeName(tag)),
          ],
          selected: selected,
          anchor: context,
        );
        if (picked != null && picked.$1 != group) onSelect(picked.$1);
      },
      child: Row(
        children: [
          Text(
            l10n.proxyGroup,
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: tone.ink),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: TextStyle(fontSize: 13, color: tone.mut),
            ),
          ),
          const SizedBox(width: 4),
          Icon(CsIcons.expandMore, size: 20, color: tone.mut),
        ],
      ),
    );
  }
}
