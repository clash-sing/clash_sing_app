import 'package:flutter/semantics.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/append_rules/add_rule_cubit.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/rule_group_row.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/edge_fade.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/utils/process_rule.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 添加规则：就在规则页里完成，不弹窗。
///
/// 收起时是一块「添加规则」。点它在原地展开：规则类型（一排可以横向滑的胶囊）、
/// 规则内容（输入框）、去向（三选一；本订阅规则选「代理」时下面多一行「代理组」），最下面是「取消」和「添加」。
/// 加号在展开时转成叉。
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
  late AddRuleCubit _cubit = AddRuleCubit(profileId: widget.profileId);
  final _value = TextEditingController();
  final _focus = FocusNode();
  final _invalid = ValueNotifier<int>(0);
  final _types = RuleRegistry.selectable;

  /// 规则类型每一项的字：选中靠边的一项时，用它把那一项滚到这一排的中间。
  late final _typeKeys = List.generate(_types.length, (_) => GlobalKey());
  bool _open = false;
  int _type = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    final i = _types.indexOf(_cubit.state.inputConfig);
    if (i >= 0) _type = i;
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
      _error = null;
    });
    widget.onOpenChanged?.call(_open);
    if (_open) {
      _focus.requestFocus();
    } else {
      _focus.unfocus();
    }
  }

  bool _submitting = false;

  Future<void> _submit() async {
    final l10n = S.of(context);
    final config = _types[_type];
    final raw = _value.text.trim();
    final text = isProcessRule(config.name) ? tidyProcessRule(config.name, raw) : raw;
    final regex = config.regex;
    final error = text.isEmpty
        ? l10n.pleaseInputRule
        : (regex != null && !RegExp(regex).hasMatch(text) ? l10n.ruleFormatError : null);
    if (error != null) {
      // 没填对：输入框抖一下，下面写出原因
      setState(() => _error = error);
      _invalid.value++;
      // 抖一下和变红只有看得见的人能收到：读屏播报原因
      SemanticsService.sendAnnouncement(View.of(context), error, Directionality.of(context));
      return;
    }
    // 写库期间不接第二次提交（「添加」和键盘的完成键可以先后按到）
    if (_submitting) return;
    _submitting = true;
    _cubit.updateRuleConfig(config);
    _cubit.updateRuleValue(text);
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
    // 这一条已经落库：换一个新的表单状态，收起
    final old = _cubit;
    setState(() {
      _cubit = AddRuleCubit(profileId: widget.profileId);
      _value.clear();
      _error = null;
      _open = false;
    });
    widget.onOpenChanged?.call(false);
    _focus.unfocus();
    old.close();
  }

  /// 替用户填好内容，光标放在末尾。
  void _fill(String text) => _value.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  bool _picking = false;

  /// 打开系统的文件选择框选一个程序，按类型填文件名或完整路径。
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
      _fill(_types[_type].name == RuleRegistry.processName ? file.name : path);
      _error = null;
    });
  }

  void _selectType(int i) {
    setState(() {
      // 从进程路径换成进程名：只留文件名，不用重选
      if (_types[_type].name == RuleRegistry.processPath && _types[i].name == RuleRegistry.processName) {
        _fill(tidyProcessRule(RuleRegistry.processPath, _value.text.trim()).split(RegExp(r'[\\/]')).last);
      }
      _type = i;
      _error = null;
    });
    // 选中的那一项靠边（两头是渐隐的）时滚到中间，和节点页的代理组标签一样。
    // 只滚这一排：`Scrollable.ensureVisible` 会连外面的整页一起滚（规则页是上下滚的），
    // 所以直接找最近的那个可滚动组件
    final target = _typeKeys[i].currentContext;
    final box = target?.findRenderObject();
    if (target == null || box == null) return;
    Scrollable.of(target).position.ensureVisible(
      box,
      alignment: 0.5,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.select,
      curve: Motion.slide,
    );
  }

  String _targetLabel(S l10n, AppendRuleTarget t) => switch (t) {
    AppendRuleTarget.direct => l10n.direct,
    AppendRuleTarget.reject => l10n.block,
    AppendRuleTarget.match => l10n.ruleTargetProxy,
  };

  /// 表单底下的动作键：胶囊形，高 48。
  Widget _action({
    required Key key,
    required String label,
    required Color color,
    required Color ink,
    required VoidCallback onTap,
  }) => Pressable(
    key: key,
    scale: 0.97,
    focusRadius: const BorderRadius.all(Radius.circular(999)),
    onTap: onTap,
    child: DecoratedBox(
      decoration: ShapeDecoration(shape: const StadiumBorder(), color: color),
      child: SizedBox(
        height: pointerExtent(48),
        child: Center(
          child: CjkLift(
            text: label,
            fontSize: 13,
            child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ink)),
          ),
        ),
      ),
    ),
  );

  static const _noLine = UnderlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(Tiles.inner)),
    borderSide: BorderSide.none,
  );

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    const inner = Radius.circular(Tiles.inner);
    const outer = Radius.circular(Tiles.outer);
    final bottom = widget.joinBottom ? inner : outer;
    final config = _types[_type];
    const targets = AppendRuleTarget.values;
    final process = isProcessRule(config.name);
    // macOS 的一个应用常由几个程序组成，只填选中的那一个不够，所以只有 Windows 能选
    final canPick = process && defaultTargetPlatform == TargetPlatform.windows;
    final groups = widget.groups;
    final pickGroup =
        groups != null && groups.others.isNotEmpty && _cubit.state.target == AppendRuleTarget.match;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Tile(
          key: const ValueKey('add-rule'),
          expanded: _open,
          radius: BorderRadius.vertical(top: outer, bottom: _open ? inner : bottom),
          padding: const EdgeInsets.fromLTRB(18, 8, 10, 8),
          onTap: _toggle,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  l10n.addRule,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: tone.ink),
                ),
              ),
              // 收起时是深蓝的「+」（这一页唯一的主要动作）。展开后它是「×」（取消），退成中性色：
              // 深蓝让给下面的「添加」；有改动等着「重新连接」时也退成中性色，深蓝让给「重新连接」。
              // 一页里不同时有两个深蓝的动作
              Container(
                key: const ValueKey('add-rule-mark'),
                width: 36,
                height: 36,
                decoration: BoxDecoration(shape: BoxShape.circle, color: _open || widget.quiet ? tone.page : tone.sel),
                child: AnimatedRotation(
                  // 展开时加号转成叉
                  turns: _open ? 0.125 : 0,
                  duration: still ? Duration.zero : (_open ? Motion.open : Motion.close),
                  curve: Motion.slide,
                  child: Icon(CsIcons.add, size: 22, color: _open || widget.quiet ? tone.ink : tone.onSel),
                ),
              ),
            ],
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
                      // 规则类型：一排胶囊，横向滑
                      Container(
                        // 系统字号调大时跟着长高，不裁字
                        height: scaledExtent(context, pointerExtent(52)),
                        decoration: BoxDecoration(color: isDesktopPlatform ? DesktopLook.fill(tone) : tone.card, borderRadius: const BorderRadius.all(inner)),
                        child: EdgeFade(
                          child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Center(
                            child: SlideStrip(
                              key: const ValueKey('rule-types'),
                              count: _types.length,
                              selected: _type,
                              gap: 2,
                              labelOf: (i) => _types[i].getLabel(context),
                              onSelect: _selectType,
                              itemBuilder: (context, i, selected) => Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: CjkLift(
                                  text: _types[i].getLabel(context),
                                  fontSize: AppType.s13,
                                  child: Text(
                                    _types[i].getLabel(context),
                                    key: _typeKeys[i],
                                    maxLines: 1,
                                    style: const TextStyle(fontSize: AppType.s13),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        ),
                      ),
                      const SizedBox(height: Tiles.gap),
                      Shake(
                        signal: _invalid,
                        // 聚焦是整块一圈的深蓝框，值不合规是红框（见 FieldFrame）；输入框自己不画线
                        child: FieldFrame(
                          radius: const BorderRadius.all(inner),
                          error: _error != null,
                          child: TextField(
                          key: const ValueKey('rule-value'),
                          controller: _value,
                          focusNode: _focus,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submit(),
                          onChanged: (_) {
                            if (_error != null) setState(() => _error = null);
                          },
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: isDesktopPlatform ? DesktopLook.fill(tone) : tone.card,
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                            // 标签写这一种类型怎么匹配，占位写一个例子
                            labelText: _error ?? config.getDesc(context),
                            labelStyle: TextStyle(fontSize: 14, color: _error != null ? tone.bad : tone.mut),
                            hintText: config.example,
                            hintStyle: TextStyle(fontSize: 14, color: tone.mut),
                            contentPadding: const EdgeInsets.fromLTRB(18, 10, 14, 12),
                            suffixIconConstraints: const BoxConstraints(),
                            suffixIcon: !canPick
                                ? null
                                : Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: Capsule(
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
                                  ),
                            // 这个边框只用来给底色定圆角，不画线
                            border: _noLine,
                            enabledBorder: _noLine,
                            focusedBorder: _noLine,
                          ),
                        ),
                        ),
                      ),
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
                      Row(
                        children: [
                          Expanded(
                            child: _action(
                              key: const ValueKey('rule-cancel'),
                              label: l10n.cancel,
                              color: tone.card,
                              ink: tone.ink,
                              onTap: _toggle,
                            ),
                          ),
                          const SizedBox(width: Tiles.gap * 2),
                          Expanded(
                            // 展开后这一页唯一的深蓝动作
                            child: _action(
                              key: const ValueKey('rule-confirm'),
                              label: l10n.add,
                              color: tone.sel,
                              ink: tone.onSel,
                              onTap: _submit,
                            ),
                          ),
                        ],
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
