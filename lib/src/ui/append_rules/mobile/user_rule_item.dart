import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/rule_group_row.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:material_ui/material_ui.dart';

/// 去向的存储值，顺序就是三块的顺序。
const kRuleTargets = ['direct', 'reject', 'match'];

/// 去向的叫法：和添加规则时同一套，不显示存储值。
String ruleTargetLabel(S l10n, String target) => switch (target.toLowerCase()) {
  'direct' => l10n.direct,
  'reject' || 'block' => l10n.block,
  'match' => l10n.ruleTargetProxy,
  _ => target,
};

/// 自己加的一条规则。点一下在原地展开：改去向（三选一，「代理」还能选代理组；改了立即生效）、删除。
class UserRuleTile extends StatefulWidget {
  const UserRuleTile({
    super.key,
    required this.entry,
    required this.radius,
    required this.onTarget,
    required this.onDelete,
    this.groups,
    this.picked,
    this.onPick,
  });

  final AppendRuleEntry entry;
  final BorderRadius radius;
  final ValueChanged<String> onTarget;
  final VoidCallback onDelete;

  /// 去向是「代理」时可以选的代理组；null 是不能选（全局规则、配置还没读到）。
  final RuleGroups? groups;

  /// 多选时这一条选没选中；不在多选时是 null。多选时点这一块是选它（[onPick]），不展开。
  final bool? picked;
  final VoidCallback? onPick;

  @override
  State<UserRuleTile> createState() => _UserRuleTileState();
}

class _UserRuleTileState extends State<UserRuleTile> {
  bool _open = false;

  /// 去向最近一次是「代理」时指定的组。改成直连或阻断以后还记着：再点回「代理」仍是它，
  /// 「代理组」一行收起时字也不变。
  String? _group;

  void _rememberGroup() {
    final target = widget.entry.target;
    final group = ruleTargetGroup(target);
    if (group != null || target == 'match') _group = group;
  }

  @override
  void initState() {
    super.initState();
    _rememberGroup();
  }

  @override
  void didUpdateWidget(UserRuleTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    _rememberGroup();
    // 进了多选：展开着的收起来
    if (widget.picked != null) _open = false;
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final entry = widget.entry;
    final r = widget.radius;
    const inner = Radius.circular(Tiles.inner);
    final typeLabel = RuleRegistry.rules[entry.ruleType]?.getLabel(context) ?? entry.ruleType.toUpperCase();
    final groups = widget.groups;
    final group = ruleTargetGroup(entry.target);
    // 指定的组订阅里没有了：实际走默认代理组，下面写一行原因
    final missing = group != null && groups != null && !groups.contains(group);
    final missingNote = missing ? l10n.ruleGroupMissing(displayNodeName(group)) : null;
    // 三格里选中的是哪一格：指定了代理组的也是「代理」
    final target = group == null ? entry.target.toLowerCase() : 'match';
    final targetLabel = group == null || missing ? ruleTargetLabel(l10n, target) : displayNodeName(group);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tile(
            expanded: _open,
            radius: _open ? r.copyWith(bottomLeft: inner, bottomRight: inner) : r,
            padding: const EdgeInsets.fromLTRB(18, 10, 12, 11),
            semanticLabel: [entry.value, typeLabel, targetLabel, ?missingNote].join(', '),
            selected: widget.picked,
            onTap: widget.picked != null
                ? widget.onPick
                : () {
                    setState(() => _open = !_open);
                    if (_open) revealAfterExpand(context);
                  },
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.value,
                        // 收起时最多两行；展开时显示全文（很长的域名、正则）
                        maxLines: _open ? null : 2,
                        overflow: _open ? TextOverflow.visible : TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: tone.ink),
                      ),
                      Text(
                        typeLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, color: tone.mut),
                      ),
                      if (missingNote != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(missingNote, style: TextStyle(fontSize: 11, color: tone.mut)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // 组名可能很长：最多占屏宽的三成，宽屏上到 240 为止
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: math.min(MediaQuery.sizeOf(context).width * 0.3, 240)),
                  child: Text(
                    targetLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tone.mut),
                  ),
                ),
                const SizedBox(width: 4),
                if (widget.picked != null)
                  // 多选：右边是选中的勾（没选中时留着位置，文字不左右跳）
                  Icon(CsIcons.check, size: 20, color: widget.picked! ? tone.sel : Colors.transparent)
                else
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: still ? Duration.zero : (_open ? Motion.open : Motion.close),
                    curve: Motion.slide,
                    child: Icon(CsIcons.expandMore, size: 20, color: tone.mut),
                  ),
              ],
            ),
        ),
        // 收起是展开的倒放：内容留到收完才撤掉
        Unfold(
          open: _open,
          child: Padding(
                  padding: const EdgeInsets.only(top: Tiles.gap),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SlideGrid(
                        key: const ValueKey('rule-edit-target'),
                        count: kRuleTargets.length,
                        columns: kRuleTargets.length,
                        itemHeight: pointerExtent(48),
                        joinTop: true,
                        joinBottom: true,
                        selected: kRuleTargets.indexOf(target),
                        labelOf: (i) => l10n.a11yRuleTarget(ruleTargetLabel(l10n, kRuleTargets[i])),
                        onSelect: (i) {
                          if (kRuleTargets[i] == target) return;
                          // 记着的组订阅里还有才用它；它现在是默认代理组也算还有
                          final kept = groups?.contains(_group) == true ? _group : null;
                          widget.onTarget(kRuleTargets[i] == 'match' ? proxyRuleTarget(kept) : kRuleTargets[i]);
                        },
                        itemBuilder: (context, i, selected) => FitLabel(
                          ruleTargetLabel(l10n, kRuleTargets[i]),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Unfold(
                        open: groups != null && groups.others.isNotEmpty && target == 'match',
                        child: groups == null
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.only(top: Tiles.gap),
                                child: RuleGroupRow(
                                  groups: groups,
                                  group: _group,
                                  radius: const BorderRadius.all(inner),
                                  onSelect: (group) => widget.onTarget(proxyRuleTarget(group)),
                                ),
                              ),
                      ),
                      const SizedBox(height: Tiles.gap),
                      Tile(
                        key: const ValueKey('rule-delete'),
                        solid: true,
                        button: true,
                        radius: BorderRadius.only(
                          topLeft: inner,
                          topRight: inner,
                          bottomLeft: r.bottomLeft,
                          bottomRight: r.bottomRight,
                        ),
                        minHeight: 48,
                        padding: EdgeInsets.zero,
                        onTap: widget.onDelete,
                        child: Center(
                          child: FitLabel(
                            l10n.delete,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: tone.bad),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}
