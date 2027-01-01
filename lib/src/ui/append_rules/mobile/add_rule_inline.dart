import 'dart:math' as math;

import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/append_rules/add_rule_form.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/rule_group_row.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/rule_type_row.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:material_ui/material_ui.dart';

/// 添加规则：就在规则页里完成，不弹窗。
///
/// 收起时是一行看起来像输入框的「域名、IP、端口…」和「+」。点它就在原地开始填：
/// 内容（输入框）、匹配方式（跟着内容自动认，认得不对点它换一种）、
/// 去向（三选一；本订阅规则选「代理」时下面多一行「代理组」），最下面是「添加」。
/// 加号在展开时转成叉，点它取消。
class AddRuleInline extends StatefulWidget {
  const AddRuleInline({
    super.key,
    required this.profileId,
    required this.joinBottom,
    required this.onAdded,
    this.groups,
    this.onOpenChanged,
    this.quiet = false,
    this.askOnBack = false,
  });

  /// 这一页眼下有更要紧的动作（有改动等着「重新连接」）：收起时的「+」退成中性色，
  /// 深蓝让给那个动作。
  final bool quiet;

  /// 填到一半时按返回，先问一句再离开。
  final bool askOnBack;

  /// 数据域：null = 保存到全局层，否则保存到对应订阅层。
  final int? profileId;

  /// 去向是「代理」时可以选的代理组；null 是不能选（全局规则、配置还没读到）。
  final RuleGroups? groups;

  /// 下面还接着规则列表（这一组的下角是小圆角）。
  final bool joinBottom;
  final ValueChanged<AppendRuleEntry> onAdded;

  /// 表单展开（true）或收起（false）时告诉外面：展开时表单自己收了尾，下面的规则要另起一组。
  final ValueChanged<bool>? onOpenChanged;

  @override
  State<AddRuleInline> createState() => _AddRuleInlineState();
}

class _AddRuleInlineState extends State<AddRuleInline> with AddRuleForm {
  @override
  int? get formProfileId => widget.profileId;

  bool _open = false;

  /// 「+」和「×」之间转过：第一次出现时不转。
  bool _turned = false;

  void _toggle() {
    setState(() {
      _open = !_open;
      _turned = true;
      // 打开时才清：收起的过程里内容还看得见
      if (_open) _reset();
    });
    widget.onOpenChanged?.call(_open);
    if (_open) {
      ruleFocus.requestFocus();
    } else {
      ruleFocus.unfocus();
    }
  }

  void _reset() {
    ruleText.clear();
    chosenType = null;
    ruleError = null;
    formCubit.updateTarget(AppendRuleTarget.direct);
    formCubit.updateGroup(null);
  }

  Future<void> _submit() async {
    // 正在收起：这一条已经存下或取消了，但键盘还能按到「添加」
    if (!_open) return;
    // 写库回来时这块表单可能已经不在了：上层的回调现在就取出来
    final onAdded = widget.onAdded;
    final entry = await submitRule();
    if (entry == null) return;
    onAdded(entry);
    if (!mounted) return;
    // 这一条已经落库：收起。内容留到下次打开时才清
    setState(() {
      _open = false;
      _turned = true;
    });
    widget.onOpenChanged?.call(false);
    ruleFocus.unfocus();
  }

  Future<void> _confirmLeave() async {
    final l10n = S.of(context);
    final leave = await showConfirmSheet(
      context,
      title: l10n.discardAddTitle,
      message: l10n.discardAddMessage,
      confirmLabel: l10n.discard,
      cancelLabel: l10n.keepEditing,
      destructive: true,
    );
    if (leave && mounted) Navigator.of(context).pop();
  }

  void _selectType(String type) => setState(() {
    chosenType = type;
    ruleError = null;
  });

  /// 「匹配方式」一行右边的字：类型，和它怎么匹配。会改写内容的（网址只取域名）写改写后的值，
  /// 端口范围的说明是一个例子，容易看成认出来的范围，也写值。
  String _matchLabel(BuildContext context) {
    final l10n = S.of(context);
    final match = ruleMatch;
    if (match == null) return ruleText.text.trim().isEmpty ? l10n.ruleMatchAuto : l10n.ruleMatchPick;
    final config = RuleRegistry.rules[match.type]!;
    final showValue =
        match.value.isNotEmpty &&
        (match.type == RuleRegistry.portRange ||
            match.type == RuleRegistry.sourcePortRange ||
            match.value.toLowerCase() != ruleText.text.trim().toLowerCase());
    return '${config.getLabel(context)} · ${showValue ? match.value : config.getDesc(context)}';
  }

  /// 第一行右边的圆：收起时是深蓝的「+」（这一页唯一的主要动作）。展开后它是「×」（取消），
  /// 退成中性色：深蓝让给下面的「添加」；有改动等着「重新连接」时也退成中性色，深蓝让给「重新连接」。
  /// 一页里不同时有两个深蓝的动作。
  Widget _mark(AppTone tone) {
    final plain = _open || widget.quiet;
    final to = _open ? 0.125 : 0.0;
    return Container(
      key: const ValueKey('add-rule-mark'),
      width: 36,
      height: 36,
      decoration: BoxDecoration(shape: BoxShape.circle, color: plain ? tone.page : tone.sel),
      // 展开时加号转成叉，收起时转回来
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: _turned ? 0.125 - to : to, end: to),
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : (_open ? Motion.open : Motion.close),
        curve: Motion.slide,
        builder: (_, turns, child) => Transform.rotate(angle: turns * 2 * math.pi, child: child),
        child: Icon(CsIcons.add, size: 22, color: plain ? tone.ink : tone.onSel),
      ),
    );
  }

  String _targetLabel(S l10n, AppendRuleTarget t) => switch (t) {
    AppendRuleTarget.direct => l10n.direct,
    AppendRuleTarget.reject => l10n.block,
    AppendRuleTarget.match => l10n.ruleTargetProxy,
  };

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    const inner = Radius.circular(Tiles.inner);
    const outer = Radius.circular(Tiles.outer);
    final bottom = widget.joinBottom ? inner : outer;
    const targets = AppendRuleTarget.values;
    final type = ruleMatch?.type;
    // 收起和填写时第一行一样高，点开时下面不跳
    final rowHeight = scaledExtent(context, 60);
    const fieldRadius = BorderRadius.vertical(top: outer, bottom: inner);
    final groups = widget.groups;
    final pickGroup =
        groups != null && groups.others.isNotEmpty && formCubit.state.target == AppendRuleTarget.match;
    final canLeave = !widget.askOnBack || !_open || ruleText.text.trim().isEmpty;
    return PopScope(
      canPop: canLeave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !canLeave) _confirmLeave();
      },
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_open)
          Tile(
            key: const ValueKey('add-rule'),
            expanded: false,
            solid: true,
            minHeight: rowHeight,
            radius: BorderRadius.vertical(top: outer, bottom: bottom),
            padding: const EdgeInsets.fromLTRB(18, 8, 12, 8),
            semanticLabel: [l10n.addRule, ruleInputHint(context)].join(l10n.a11ySeparator),
            onTap: _toggle,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    ruleInputHint(context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, color: tone.mut),
                  ),
                ),
                const SizedBox(width: 8),
                _mark(tone),
              ],
            ),
          )
        else
          Shake(
            signal: ruleInvalid,
            // 聚焦是整块一圈的深蓝框，值不合规是红框（见 FieldFrame）；输入框自己不画线
            child: FieldFrame(
              radius: fieldRadius,
              error: ruleError != null,
              child: Container(
                constraints: BoxConstraints(minHeight: pointerExtent(rowHeight)),
                decoration: BoxDecoration(
                  color: tone.card,
                  borderRadius: fieldRadius,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('rule-value'),
                        controller: ruleText,
                        focusNode: ruleFocus,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        // 匹配方式跟着内容变
                        onChanged: (_) => setState(() => ruleError = null),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 0),
                        decoration: InputDecoration(
                          filled: false,
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          labelText: ruleError ?? l10n.addRule,
                          labelStyle: TextStyle(fontSize: 14, color: ruleError != null ? tone.bad : tone.mut),
                          hintText: RuleRegistry.rules[chosenType]?.example ?? ruleInputHint(context),
                          hintStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: tone.mut),
                          contentPadding: const EdgeInsets.fromLTRB(18, 8, 8, 8),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                    // 圆的右边和收起时的「+」在同一个位置
                    Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12 - (pointerExtent(48) - 36) / 2),
                      child: Pressable(
                        key: const ValueKey('rule-cancel'),
                        scale: 0.92,
                        focusRadius: const BorderRadius.all(Radius.circular(999)),
                        semanticLabel: l10n.cancel,
                        minTouch: pointerExtent(48),
                        onTap: _toggle,
                        child: _mark(tone),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        // 收起是展开的倒放：表单留到收完才撤掉
        Unfold(
          open: _open,
          child: Padding(
                  padding: const EdgeInsets.only(top: Tiles.gap),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      RuleTypeRow(type: type, value: _matchLabel(context), onSelect: _selectType),
                      const SizedBox(height: Tiles.gap),
                      // 去向：三选一
                      SlideGrid(
                        key: const ValueKey('rule-target'),
                        count: targets.length,
                        columns: targets.length,
                        itemHeight: pointerExtent(48),
                        joinTop: true,
                        // 这一组拼块到这里为止（下面是胶囊形的动作）：下边是收尾的大圆角。
                        // 下面还有「代理组」一行时，由那一行收尾
                        joinBottom: pickGroup,
                        selected: targets.indexOf(formCubit.state.target).clamp(0, targets.length - 1),
                        labelOf: (i) => l10n.a11yRuleTarget(_targetLabel(l10n, targets[i])),
                        onSelect: (i) => setState(() => formCubit.updateTarget(targets[i])),
                        itemBuilder: (context, i, selected) => FitLabel(
                          _targetLabel(l10n, targets[i]),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                      ),
                      Unfold(
                        open: pickGroup,
                        child: groups == null
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.only(top: Tiles.gap),
                                child: RuleGroupRow(
                                  groups: groups,
                                  group: formCubit.state.group,
                                  radius: const BorderRadius.vertical(top: inner, bottom: outer),
                                  onSelect: (group) => setState(() => formCubit.updateGroup(group)),
                                ),
                              ),
                      ),
                      // 动作是胶囊，上面的选中项是拼块：形状不同，一眼分得出哪个是按钮。
                      // 和拼块之间留 8（拼块之间是 4）
                      const SizedBox(height: Tiles.gap * 2),
                      // 展开后这一页唯一的深蓝动作
                      Pressable(
                        key: const ValueKey('rule-confirm'),
                        scale: 0.97,
                        focusRadius: const BorderRadius.all(Radius.circular(999)),
                        onTap: _submit,
                        child: DecoratedBox(
                          decoration: ShapeDecoration(shape: const StadiumBorder(), color: tone.sel),
                          child: SizedBox(
                            height: pointerExtent(48),
                            child: Center(
                              child: CjkLift(
                                text: l10n.add,
                                fontSize: 13,
                                child: Text(
                                  l10n.add,
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: tone.onSel),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      // 下面紧跟着自己加的规则时，多留一点，别贴上去
                      if (widget.joinBottom) const SizedBox(height: Tiles.gap),
                    ],
                  ),
                ),
        ),
      ],
    ),
    );
  }
}
