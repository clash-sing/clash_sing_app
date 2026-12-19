import 'dart:math' as math;

import 'package:flutter/semantics.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/append_rules/add_rule_cubit.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/rule_group_row.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/rule_type_row.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/utils/process_rule.dart';
import 'package:clash_sing_app/src/utils/rule_guess.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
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
  });

  /// 这一页眼下有更要紧的动作（有改动等着「重新连接」）：收起时的「+」退成中性色，
  /// 深蓝让给那个动作。
  final bool quiet;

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

class _AddRuleInlineState extends State<AddRuleInline> {
  late final AddRuleCubit _cubit = AddRuleCubit(profileId: widget.profileId);
  final _value = TextEditingController();
  final _focus = FocusNode();
  final _invalid = ValueNotifier<int>(0);
  bool _open = false;

  /// 「+」和「×」之间转过：第一次出现时不转。
  bool _turned = false;

  /// 自己选的匹配方式；null 是跟着内容自动认。
  String? _chosen;
  String? _error;

  /// 现在按什么匹配，以及会存下来的值；认不出是 null。
  ({String type, String value})? get _match {
    final raw = _value.text.trim();
    final chosen = _chosen;
    final guess = guessRule(raw);
    if (chosen == null) return guess;
    // 选的类型和认出来的是同一种内容（域名、地址、端口范围）：网址、通配这些写法照样只取有用的部分
    final sameKind = switch (guess?.type) {
      RuleRegistry.domainSuffix => const [RuleRegistry.domainSuffix, RuleRegistry.domain, RuleRegistry.domainKeyword],
      RuleRegistry.ipCidr => const [RuleRegistry.ipCidr, RuleRegistry.sourceIpCidr],
      RuleRegistry.portRange => const [RuleRegistry.portRange, RuleRegistry.sourcePortRange],
      _ => const <String>[],
    };
    // `.cn` 按关键字匹配时，开头的点是关键字的一部分
    final dotted = chosen == RuleRegistry.domainKeyword && raw.startsWith('.');
    if (guess != null && sameKind.contains(chosen) && !dotted) return (type: chosen, value: guess.value);
    final value = switch (chosen) {
      RuleRegistry.processName || RuleRegistry.processPath => tidyProcessRule(chosen, raw),
      // 内核拿小写的域名来比
      RuleRegistry.domain || RuleRegistry.domainSuffix || RuleRegistry.domainKeyword => raw.toLowerCase(),
      _ => raw,
    };
    return (type: chosen, value: value);
  }

  @override
  void dispose() {
    _cubit.close();
    _value.dispose();
    _focus.dispose();
    _invalid.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _open = !_open;
      _turned = true;
      // 打开时才清：收起的过程里内容还看得见
      if (_open) _reset();
    });
    widget.onOpenChanged?.call(_open);
    if (_open) {
      _focus.requestFocus();
    } else {
      _focus.unfocus();
    }
  }

  void _reset() {
    _value.clear();
    _chosen = null;
    _error = null;
    _cubit.updateTarget(AppendRuleTarget.direct);
    _cubit.updateGroup(null);
  }

  bool _submitting = false;

  Future<void> _submit() async {
    // 正在收起：这一条已经存下或取消了，但键盘还能按到「添加」
    if (!_open) return;
    final l10n = S.of(context);
    final match = _match;
    final config = RuleRegistry.rules[match?.type];
    final error = match == null
        ? (_value.text.trim().isEmpty ? l10n.pleaseInputRule : l10n.ruleMatchUnknown)
        : match.value.isEmpty
        ? l10n.pleaseInputRule
        : (config!.accepts(match.value) ? null : l10n.ruleFormatError);
    if (match == null || config == null || error != null) {
      // 没填对：输入框抖一下，下面写出原因
      setState(() => _error = error);
      _invalid.value++;
      // 抖一下和变红只有看得见的人能收到：读屏播报原因
      SemanticsService.sendAnnouncement(View.of(context), error!, Directionality.of(context));
      return;
    }
    // 写库期间不接第二次提交（「添加」和键盘的完成键可以先后按到）
    if (_submitting) return;
    _submitting = true;
    _cubit.updateRuleConfig(config);
    _cubit.updateRuleValue(match.value);
    // 写库回来时这块表单可能已经不在了（切了范围、离开了页面）：上层的回调现在就取出来
    final onAdded = widget.onAdded;
    final AppendRuleEntry? entry;
    try {
      entry = await _cubit.submit();
    } finally {
      _submitting = false;
    }
    if (entry == null) return;
    // 规则已经落库：不管表单还在不在都要告诉上层，配置才会更新
    onAdded(entry);
    if (!mounted) return;
    // 这一条已经落库：收起。内容留到下次打开时才清
    setState(() {
      _open = false;
      _turned = true;
    });
    widget.onOpenChanged?.call(false);
    _focus.unfocus();
  }

  /// 替用户填好内容，光标放在末尾。
  void _fill(String text) => _value.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  bool _picking = false;

  /// 打开系统的文件选择框选一个程序：按进程路径匹配时填完整路径，否则填文件名。
  Future<void> _pickProgram() async {
    // 选择框要过一会儿才出现并锁住窗口，这之前双击会再开一个
    if (_picking) return;
    _picking = true;
    final file = await FilePicker.pickFile(
      dialogTitle: S.of(context).chooseProgram,
      type: FileType.custom,
      allowedExtensions: const ['exe'],
      // 选择框开着时不能回到窗口里切换类型
      windowsOptions: const WindowsOptions(lockParentWindow: true),
    ).whenComplete(() => _picking = false);
    final path = file?.path;
    if (file == null || path == null || !mounted) return;
    setState(() {
      _fill(_match?.type == RuleRegistry.processPath ? path : file.name);
      _error = null;
    });
  }

  void _selectType(String type) => setState(() {
    // 从进程路径换成进程名：只留文件名，不用重选
    final match = _match;
    if (match != null && match.type == RuleRegistry.processPath && type == RuleRegistry.processName) {
      _fill(match.value.split(RegExp(r'[\\/]')).last);
    }
    _chosen = type;
    _error = null;
  });

  /// 「匹配方式」一行右边的字：类型，和它怎么匹配。会改写内容的（网址只取域名）写改写后的值，
  /// 端口范围的说明是一个例子，容易看成认出来的范围，也写值。
  String _matchLabel(BuildContext context) {
    final l10n = S.of(context);
    final match = _match;
    if (match == null) return _value.text.trim().isEmpty ? l10n.ruleMatchAuto : l10n.ruleMatchPick;
    final config = RuleRegistry.rules[match.type]!;
    final showValue =
        match.value.isNotEmpty &&
        (match.type == RuleRegistry.portRange ||
            match.type == RuleRegistry.sourcePortRange ||
            match.value.toLowerCase() != _value.text.trim().toLowerCase());
    return '${config.getLabel(context)} · ${showValue ? match.value : config.getDesc(context)}';
  }

  /// 没选匹配方式时输入框里的提示：列出认得出的几种。
  String _hint(BuildContext context) {
    final app = switch (defaultTargetPlatform) {
      _ when !isDesktopPlatform => RuleRegistry.packageName,
      TargetPlatform.windows => RuleRegistry.processName,
      _ => RuleRegistry.processPath,
    };
    return S.of(context).ruleInputHint(RuleRegistry.rules[app]!.getLabel(context).toLowerCase());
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
    final type = _match?.type;
    final process = type != null && isProcessRule(type);
    // macOS 的一个应用常由几个程序组成，只填选中的那一个不够，所以只有 Windows 能选
    final canPick =
        defaultTargetPlatform == TargetPlatform.windows && (process || (_chosen == null && _value.text.trim().isEmpty));
    // 收起和填写时第一行一样高，点开时下面不跳
    final rowHeight = scaledExtent(context, 60);
    final fill = isDesktopPlatform ? DesktopLook.fill(tone) : tone.card;
    // 鼠标操作的平台上行和输入框都是小圆角（见 Tile）
    final fieldRadius = BorderRadius.vertical(top: isDesktopPlatform ? inner : outer, bottom: inner);
    final fieldPad = isDesktopPlatform ? 6.0 : 8.0;
    final groups = widget.groups;
    final pickGroup =
        groups != null && groups.others.isNotEmpty && _cubit.state.target == AppendRuleTarget.match;
    return Column(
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
            semanticLabel: [l10n.addRule, _hint(context)].join(l10n.a11ySeparator),
            onTap: _toggle,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    _hint(context),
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
            signal: _invalid,
            // 聚焦是整块一圈的深蓝框，值不合规是红框（见 FieldFrame）；输入框自己不画线
            child: FieldFrame(
              radius: fieldRadius,
              error: _error != null,
              child: Container(
                constraints: BoxConstraints(minHeight: pointerExtent(rowHeight)),
                decoration: BoxDecoration(
                  color: fill,
                  borderRadius: fieldRadius,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('rule-value'),
                        controller: _value,
                        focusNode: _focus,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _submit(),
                        // 匹配方式跟着内容变
                        onChanged: (_) => setState(() => _error = null),
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        decoration: InputDecoration(
                          filled: false,
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          labelText: _error ?? l10n.addRule,
                          labelStyle: TextStyle(fontSize: 14, color: _error != null ? tone.bad : tone.mut),
                          hintText: RuleRegistry.rules[_chosen]?.example ?? _hint(context),
                          hintStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w400, color: tone.mut),
                          contentPadding: EdgeInsets.fromLTRB(18, fieldPad, 8, fieldPad),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                      ),
                    ),
                    if (canPick)
                      Capsule(
                        key: const ValueKey('pick-program'),
                        size: CapsuleSize.action,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        color: tone.page,
                        onTap: _pickProgram,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(CsIcons.folderOpen, size: 16, color: tone.ink),
                            const SizedBox(width: 6),
                            CapsuleLabel(l10n.chooseProgram, size: CapsuleSize.action, color: tone.ink),
                          ],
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
                      // 系统代理模式下，不走系统代理的程序内核看不到，按程序的规则也就不起作用
                      if (process &&
                          context.select((GlobalSettingsCubit c) => c.state.proxyMode == ProxyMode.systemProxy))
                        Padding(
                          key: const ValueKey('process-rule-note'),
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 6),
                          child: Text(
                            l10n.processRuleProxyNote,
                            style: TextStyle(fontSize: 12, height: 1.45, color: tone.mut),
                          ),
                        ),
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
                        selected: targets.indexOf(_cubit.state.target).clamp(0, targets.length - 1),
                        labelOf: (i) => l10n.a11yRuleTarget(_targetLabel(l10n, targets[i])),
                        onSelect: (i) => setState(() => _cubit.updateTarget(targets[i])),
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
                                  group: _cubit.state.group,
                                  radius: const BorderRadius.vertical(top: inner, bottom: outer),
                                  onSelect: (group) => setState(() => _cubit.updateGroup(group)),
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
    );
  }
}
