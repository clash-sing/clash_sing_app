import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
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

/// 自己加的一条规则。点一下在原地展开：改去向（三选一，改了立即生效）、删除。
class UserRuleTile extends StatefulWidget {
  const UserRuleTile({
    super.key,
    required this.entry,
    required this.radius,
    required this.onTarget,
    required this.onDelete,
    this.picked,
    this.onPick,
  });

  final AppendRuleEntry entry;
  final BorderRadius radius;
  final ValueChanged<String> onTarget;
  final VoidCallback onDelete;

  /// 多选时这一条选没选中；不在多选时是 null。多选时点这一块是选它（[onPick]），不展开。
  final bool? picked;
  final VoidCallback? onPick;

  @override
  State<UserRuleTile> createState() => _UserRuleTileState();
}

class _UserRuleTileState extends State<UserRuleTile> {
  bool _open = false;

  @override
  void didUpdateWidget(UserRuleTile oldWidget) {
    super.didUpdateWidget(oldWidget);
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
    final targetLabel = ruleTargetLabel(l10n, entry.target);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tile(
            expanded: _open,
            radius: _open ? r.copyWith(bottomLeft: inner, bottomRight: inner) : r,
            padding: const EdgeInsets.fromLTRB(18, 10, 12, 11),
            semanticLabel: '${entry.value}, $typeLabel, $targetLabel',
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
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  targetLabel,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tone.mut),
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
                        selected: kRuleTargets.indexOf(entry.target.toLowerCase()),
                        labelOf: (i) => l10n.a11yRuleTarget(ruleTargetLabel(l10n, kRuleTargets[i])),
                        onSelect: (i) {
                          if (kRuleTargets[i] != entry.target) widget.onTarget(kRuleTargets[i]);
                        },
                        itemBuilder: (context, i, selected) => FitLabel(
                          ruleTargetLabel(l10n, kRuleTargets[i]),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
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
