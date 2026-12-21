import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:material_ui/material_ui.dart';

/// 生成的 Rule 中列表型字段建模为 Object?（可为 List），展示前统一转字符串列表
List<String>? _strList(Object? value) =>
    value is List ? value.map((e) => e.toString()).toList() : null;

/// 订阅自带规则里的一行：一种匹配类型、它的全部值、去向。
class OriginalRuleRow {
  const OriginalRuleRow({required this.type, required this.values, required this.target});

  /// 规则类型的键（`domain_suffix` 等）。
  final String type;
  final List<String> values;

  /// 去向：出站或代理组的名字；没有出站时是动作（reject 等）。
  final String target;

  String typeLabel(BuildContext context) {
    final config = RuleRegistry.rules[type];
    if (config != null) return config.getLabel(context);
    final l10n = S.of(context);
    // 这两种不在「可添加的规则类型」里，但订阅里会有
    return switch (type) {
      'ip_is_private' => l10n.ruleLabelIpIsPrivate,
      'rule_set' => l10n.ruleLabelRuleSet,
      _ => type.toUpperCase(),
    };
  }

  String targetLabel(S l10n) => switch (target.toLowerCase()) {
    'direct' => l10n.direct,
    'reject' || 'block' => l10n.block,
    _ => target,
  };
}

/// [values] 写成一行：前两个，多于两个时写「等 N 个」。
String ruleValuesSummary(S l10n, List<String> values) =>
    values.length > 2 ? l10n.andMore('${values[0]}, ${values[1]}', values.length) : values.join(', ');

/// [values] 一行一个。值可能有几千个，一次排几千行会卡住：只排前 80 个，其余写个数。
String ruleValuesText(S l10n, List<String> values) {
  const cap = 80;
  return values.length > cap
      ? '${values.take(cap).join('\n')}\n${l10n.moreValues(values.length - cap)}'
      : values.join('\n');
}

/// 配置自带的规则拆成行。可能有几千个值：按列表对象缓存，别的原因重建时不重算。
List<OriginalRuleRow> originalRowsOf(List<Rule> rules) =>
    _rowsCache[rules] ??= [for (final rule in rules) ...originalRuleRows(rule)];

final _rowsCache = Expando<List<OriginalRuleRow>>();

/// 把一条订阅自带的规则拆成若干行（一种匹配类型一行）。
List<OriginalRuleRow> originalRuleRows(Rule rule) {
  final target = rule.outbound ?? rule.action ?? '';
  final rows = <OriginalRuleRow>[];
  void add(String type, List<String>? values) {
    if (values != null && values.isNotEmpty) {
      rows.add(OriginalRuleRow(type: type, values: values, target: target));
    }
  }

  add(RuleRegistry.domain, _strList(rule.domain));
  add(RuleRegistry.domainSuffix, _strList(rule.domainSuffix));
  add(RuleRegistry.domainKeyword, _strList(rule.domainKeyword));
  add(RuleRegistry.domainRegex, _strList(rule.domainRegex));
  add(RuleRegistry.sourceIpCidr, _strList(rule.sourceIpCidr));
  // TODO: 添加规则："source_ip_is_private": false,
  add(RuleRegistry.ipCidr, _strList(rule.ipCidr));
  if (rule.ipIsPrivate != null) add('ip_is_private', [rule.ipIsPrivate.toString()]);
  add(RuleRegistry.processName, _strList(rule.processName));
  add(RuleRegistry.processPath, _strList(rule.processPath));
  add(RuleRegistry.packageName, _strList(rule.packageName));
  add('rule_set', _strList(rule.ruleSet));
  return rows;
}

/// 配置自带的规则：平时是一行，写明来源和条数；点一下原地展开，列出每一条（只能看）。
class OriginalRules extends StatefulWidget {
  const OriginalRules({super.key, required this.rows, required this.appDefault});

  final List<OriginalRuleRow> rows;

  /// 是 App 的默认规则，不是订阅写的。
  final bool appDefault;

  @override
  State<OriginalRules> createState() => _OriginalRulesState();
}

class _OriginalRulesState extends State<OriginalRules> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final count = widget.rows.length;
    final title = widget.appDefault ? l10n.appDefaultRules(count) : l10n.builtInRulesCount(count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tile(
          key: const ValueKey('original-rules'),
          expanded: _open,
          radius: tileRadius(index: 0, count: _open ? count + 1 : 1),
          padding: const EdgeInsets.fromLTRB(18, 10, 12, 11),
          semanticLabel: [title, if (widget.appDefault) l10n.appDefaultRulesNote].join(l10n.a11ySeparator),
          onTap: () {
            setState(() => _open = !_open);
            if (_open) revealAfterExpand(context);
          },
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: tone.mut)),
                    if (widget.appDefault)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          l10n.appDefaultRulesNote,
                          style: TextStyle(fontSize: 11, height: 1.45, color: tone.mut),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              AnimatedRotation(
                turns: _open ? 0.5 : 0,
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : (_open ? Motion.open : Motion.close),
                curve: Motion.slide,
                child: Icon(CsIcons.expandMore, size: 20, color: tone.mut),
              ),
            ],
          ),
        ),
        Unfold(
          open: _open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, row) in widget.rows.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: Tiles.gap),
                  child: OriginalRuleTile(row: row, radius: tileRadius(index: i + 1, count: count + 1)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 订阅自带规则的一块。
///
/// 收起时一行：类型（中文名）、前两个值、去向；值多于两个时写「等 N 个」。
/// 点一下在原地展开，列出全部的值（一行一个，长的值不再截断）；再点收起。
class OriginalRuleTile extends StatefulWidget {
  const OriginalRuleTile({super.key, required this.row, required this.radius});

  final OriginalRuleRow row;
  final BorderRadius radius;

  @override
  State<OriginalRuleTile> createState() => _OriginalRuleTileState();
}

class _OriginalRuleTileState extends State<OriginalRuleTile> {
  bool _open = false;

  /// 正在收起：这期间继续画展开的那些值（高度在收），收完才换回一行摘要。
  /// 一点收起就换成摘要的话，摘要下面是一块空白，然后才合上。
  bool _closing = false;
  Timer? _closingTimer;

  @override
  void dispose() {
    _closingTimer?.cancel();
    super.dispose();
  }

  void _toggle() {
    final still = MediaQuery.disableAnimationsOf(context);
    _closingTimer?.cancel();
    setState(() {
      _open = !_open;
      _closing = !_open && !still;
    });
    if (_open) {
      revealAfterExpand(context);
    } else if (_closing) {
      _closingTimer = Timer(Motion.close, () {
        if (mounted) setState(() => _closing = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    // 「是不是局域网地址」这种开关型的规则，值写成「是 / 否」
    final values = widget.row.type == 'ip_is_private'
        ? [for (final v in widget.row.values) v == 'true' ? l10n.yes : l10n.no]
        : widget.row.values;
    final still = MediaQuery.disableAnimationsOf(context);
    final summary = ruleValuesSummary(l10n, values);
    final expandedText = ruleValuesText(l10n, values);
    final valueStyle = TextStyle(fontSize: 13, height: 1.45, fontWeight: FontWeight.w600, color: tone.ink);
    return Tile(
      radius: widget.radius,
      padding: const EdgeInsets.fromLTRB(18, 9, 12, 10),
      minHeight: 48,
      expanded: _open,
      // 读屏：类型，值，去向。最后那段小字单独读只是一个词，听不出是去向
      semanticLabel: [
        widget.row.typeLabel(context),
        (_open ? expandedText : summary).replaceAll('\n', l10n.a11ySeparator),
        l10n.a11yRuleTarget(widget.row.targetLabel(l10n)),
      ].join(l10n.a11ySeparator),
      onTap: _toggle,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(widget.row.typeLabel(context), style: TextStyle(fontSize: 11, color: tone.mut)),
                AnimatedSize(
                  duration: still ? Duration.zero : (_open ? Motion.open : Motion.close),
                  curve: Motion.slide,
                  alignment: Alignment.topLeft,
                  child: _closing
                      // 只占一行的高度（收起后的高度），展开的值从上往下画出去，由外面收着的高度裁掉
                      ? SizedBox(
                          width: double.infinity,
                          height: MediaQuery.textScalerOf(context).scale(13) * 1.45,
                          child: OverflowBox(
                            alignment: Alignment.topLeft,
                            minHeight: 0,
                            maxHeight: double.infinity,
                            child: Text(expandedText, style: valueStyle),
                          ),
                        )
                      : Text(
                          _open ? expandedText : summary,
                          maxLines: _open ? null : 1,
                          overflow: _open ? TextOverflow.visible : TextOverflow.ellipsis,
                          style: valueStyle,
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: Text(
                    widget.row.targetLabel(l10n),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tone.mut),
                  ),
                ),
                ...[
                  const SizedBox(width: 2),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: still ? Duration.zero : (_open ? Motion.open : Motion.close),
                    curve: Motion.slide,
                    child: Icon(CsIcons.expandMore, size: 20, color: tone.mut),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
