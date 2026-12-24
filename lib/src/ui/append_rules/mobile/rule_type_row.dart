import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:material_ui/material_ui.dart';

/// 「匹配方式」一行：右边写现在按什么匹配，点它换一种。和「代理组」一行同一个样子。
class RuleTypeRow extends StatelessWidget {
  const RuleTypeRow({super.key, required this.type, required this.value, required this.onSelect});

  /// 现在的类型；null 是还没有内容，或者认不出。
  final String? type;

  /// 右边的字。
  final String value;
  final ValueChanged<String> onSelect;

  /// 面板（和电脑上的下拉菜单）里的分组和顺序；当前平台不能选的不列（见 [RuleRegistry.selectable]）。
  static List<(String, List<RuleConfig>)> ruleTypeGroups(S l10n) {
    final selectable = {for (final config in RuleRegistry.selectable) config.name: config};
    return [
      for (final (title, names) in [
        (
          l10n.ruleGroupSites,
          [RuleRegistry.domainSuffix, RuleRegistry.domain, RuleRegistry.domainKeyword, RuleRegistry.domainRegex],
        ),
        (l10n.ruleGroupApps, [RuleRegistry.packageName, RuleRegistry.processName, RuleRegistry.processPath]),
        (l10n.ruleGroupAddresses, [RuleRegistry.ipCidr, RuleRegistry.port, RuleRegistry.portRange]),
        (
          l10n.ruleGroupSources,
          [RuleRegistry.sourceIpCidr, RuleRegistry.sourcePort, RuleRegistry.sourcePortRange],
        ),
      ])
        if ([for (final name in names) ?selectable[name]] case final configs when configs.isNotEmpty)
          (title, configs),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    return Tile(
      key: const ValueKey('rule-type'),
      radius: const BorderRadius.all(Radius.circular(Tiles.inner)),
      minHeight: 48,
      padding: const EdgeInsets.fromLTRB(18, 10, 12, 10),
      semanticLabel: '${l10n.ruleMatchBy}, $value',
      onTap: () async {
        final groups = ruleTypeGroups(l10n);
        final picked = await showChoiceSheet<String?>(
          context,
          title: l10n.ruleMatchBy,
          options: [
            for (final (_, configs) in groups)
              for (final config in configs) (config.name, config.getLabel(context)),
          ],
          headers: {for (final (title, configs) in groups) configs.first.name: title},
          notes: {
            for (final (_, configs) in groups)
              for (final config in configs) config.name: config.getDesc(context),
          },
          selected: type,
          anchor: context,
        );
        if (picked?.$1 case final name?) onSelect(name);
      },
      child: Row(
        children: [
          Text(
            l10n.ruleMatchBy,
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
