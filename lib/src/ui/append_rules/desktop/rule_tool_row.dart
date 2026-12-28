import 'package:clash_sing_app/src/ui/widgets/pixel_border.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/global_settings/global_settings_cubit.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/append_rules/add_rule_form.dart';
import 'package:clash_sing_app/src/ui/append_rules/desktop/rule_target_menu.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/rule_type_row.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/field_frame.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/process_rule.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 规则页顶上常驻的工具行：内容、匹配方式、去向、「添加」，下面一行说明。
///
/// 加完一条光标留在输入框里，可以接着加下一条；去向留着，匹配方式回到自动识别。
class RuleToolRow extends StatefulWidget {
  const RuleToolRow({
    super.key,
    required this.profileId,
    required this.groups,
    required this.quiet,
    required this.onAdded,
    required this.onArrowDown,
  });

  /// 数据域：null = 保存到全局层，否则保存到对应订阅层。
  final int? profileId;

  /// 去向可以选的代理组；null 是不能选（全局规则、配置还没读到）。
  final RuleGroups? groups;

  /// 这一页眼下有更要紧的动作（有改动等着「重新连接」）：「添加」不用深蓝。
  final bool quiet;
  final ValueChanged<AppendRuleEntry> onAdded;

  /// 在输入框里按向下键：走到表格里。
  final VoidCallback onArrowDown;

  @override
  State<RuleToolRow> createState() => _RuleToolRowState();
}

class _RuleToolRowState extends State<RuleToolRow> with AddRuleForm {
  @override
  int? get formProfileId => widget.profileId;

  @override
  String unknownTypeError(S l10n) => l10n.ruleTypeNeeded;

  final _typeFocus = FocusNode();

  /// 没填对时抖哪一个：认不出内容时抖匹配方式，别的抖输入框。
  final _inputShake = ValueNotifier<int>(0);
  final _typeShake = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    // 键挂在输入框自己的焦点节点上：方向键会被输入框里面的文字编辑先拿走，挂在外面收不到
    ruleFocus.onKeyEvent = _onKey;
    ruleInvalid.addListener(_onInvalid);
  }

  @override
  void dispose() {
    _typeFocus.dispose();
    _inputShake.dispose();
    _typeShake.dispose();
    super.dispose();
  }

  /// 内容认不出、要自己选匹配方式：要改的是匹配方式，报错标在它上面。
  bool get _needType => ruleError != null && ruleMatch == null && ruleText.text.trim().isNotEmpty;

  void _onInvalid() {
    if (_needType) {
      _typeShake.value++;
      _typeFocus.requestFocus();
    } else {
      _inputShake.value++;
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      // 有内容先清空；没内容了再把焦点放掉
      if (ruleText.text.isEmpty && ruleError == null) {
        node.unfocus();
      } else {
        setState(_clear);
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      widget.onArrowDown();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _clear() {
    ruleText.clear();
    chosenType = null;
    ruleError = null;
  }

  Future<void> _submit() async {
    final onAdded = widget.onAdded;
    final text = ruleText.text;
    final entry = await submitRule();
    if (entry == null) return;
    onAdded(entry);
    // 写库的这一会儿已经开始填下一条了：不清掉
    if (!mounted || ruleText.text != text) return;
    setState(_clear);
    ruleFocus.requestFocus();
  }

  /// 替用户填好内容，光标放在末尾。
  void _fill(String text) => ruleText.value = TextEditingValue(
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
      _fill(ruleMatch?.type == RuleRegistry.processPath ? path : file.name);
      ruleError = null;
    });
  }

  void _selectType(String? type) => setState(() {
    // 从进程路径换成进程名：只留文件名，不用重选
    final match = ruleMatch;
    if (match != null && match.type == RuleRegistry.processPath && type == RuleRegistry.processName) {
      _fill(match.value.split(RegExp(r'[\\/]')).last);
    }
    chosenType = type;
    ruleError = null;
  });

  /// 选中的去向，和规则里存的是同一种写法。
  String get _target => switch (formCubit.state.target) {
    AppendRuleTarget.direct => 'direct',
    AppendRuleTarget.reject => 'reject',
    AppendRuleTarget.match => proxyRuleTarget(formCubit.state.group),
  };

  void _selectTarget(String target) => setState(() {
    formCubit.updateTarget(switch (target) {
      'direct' => AppendRuleTarget.direct,
      'reject' => AppendRuleTarget.reject,
      _ => AppendRuleTarget.match,
    });
    formCubit.updateGroup(ruleTargetGroup(target));
  });

  List<ContextMenuItem> _typeItems(S l10n) => [
    ContextMenuItem(label: l10n.ruleMatchAuto, checked: chosenType == null, onSelected: () => _selectType(null)),
    for (final (title, configs) in RuleTypeRow.ruleTypeGroups(l10n))
      for (final (i, config) in configs.indexed)
        ContextMenuItem(
          label: config.getLabel(context),
          note: config.getDesc(context),
          header: i == 0 ? title : null,
          checked: chosenType == config.name,
          onSelected: () => _selectType(config.name),
        ),
  ];

  /// 工具行下面的一行：没填时写怎么加；填了写会按什么匹配；没填对写原因。
  Widget _buildHint(AppTone tone, S l10n) {
    final style = TextStyle(fontSize: AppType.s12, height: 1.35, color: tone.mut);
    Widget plain(String text) => Text(text, style: style);
    // Mac 键盘上回车那颗键叫 Return
    final hint = defaultTargetPlatform == TargetPlatform.macOS ? l10n.ruleToolHintMac : l10n.ruleToolHint;
    if (ruleError case final error?) {
      return Text(
        error,
        style: style.copyWith(color: tone.bad, fontWeight: FontWeight.w600),
      );
    }
    if (ruleText.text.trim().isEmpty) return plain(hint);
    final match = ruleMatch;
    if (match == null) return plain(l10n.ruleTypeNeeded);
    // 系统代理模式下，不走系统代理的程序内核看不到，按程序的规则也就不起作用
    if (isProcessRule(match.type) &&
        context.select((GlobalSettingsCubit c) => c.state.proxyMode == ProxyMode.systemProxy)) {
      return plain(l10n.processRuleProxyNote);
    }
    if (match.value.isEmpty) return plain(hint);
    final text = l10n.ruleMatchAs(match.value);
    final at = text.indexOf(match.value);
    // 端口范围的说明是一个例子，容易看成认出来的范围
    final range = match.type == RuleRegistry.portRange || match.type == RuleRegistry.sourcePortRange;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, at)),
          TextSpan(
            text: match.value,
            style: TextStyle(fontWeight: FontWeight.w600, color: tone.ink),
          ),
          TextSpan(text: text.substring(at + match.value.length)),
          if (!range) TextSpan(text: ' · ${RuleRegistry.rules[match.type]!.getDesc(context)}'),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }

  Widget _buildInput(AppTone tone, S l10n, double height) {
    final type = ruleMatch?.type;
    final empty = ruleText.text.trim().isEmpty;
    // macOS 的一个应用常由几个程序组成，只填选中的那一个不够，所以只有 Windows 能选
    final canPick =
        defaultTargetPlatform == TargetPlatform.windows &&
        ((type != null && isProcessRule(type)) || (chosenType == null && empty));
    final radius = PointerDensity.rowRadius;
    return Shake(
      signal: _inputShake,
      child: FieldFrame(
        radius: radius,
        error: ruleError != null && !_needType,
        child: Container(
          height: height,
          decoration: BoxDecoration(color: DesktopLook.fill(tone), borderRadius: radius),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  label: l10n.addRule,
                  child: TextField(
                    contextMenuBuilder: buildFieldMenu,
                    key: const ValueKey('rule-value'),
                    controller: ruleText,
                    focusNode: ruleFocus,
                    textInputAction: TextInputAction.done,
                    // 框架默认按回车后放掉焦点：这里留着，接着加下一条
                    onEditingComplete: () {},
                    onSubmitted: (_) => _submit(),
                    // 匹配方式和下面的说明跟着内容变
                    onChanged: (_) => setState(() => ruleError = null),
                    style: DesktopLook.fieldText(tone),
                    decoration: InputDecoration(
                      isDense: true,
                      filled: false,
                      hintText: RuleRegistry.rules[chosenType]?.example ?? ruleInputHint(context),
                      hintMaxLines: 1,
                      hintStyle: DesktopLook.fieldHint(tone),
                      contentPadding: const EdgeInsets.fromLTRB(DesktopLook.textIndent, 8, 8, 8),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
              ),
              if (canPick)
                Tooltip(
                  message: l10n.chooseProgram,
                  excludeFromSemantics: true,
                  child: HoverBuilder(
                    builder: (context, hovered) => Pressable(
                      key: const ValueKey('pick-program'),
                      scale: 0.92,
                      hoverDim: false,
                      semanticLabel: l10n.chooseProgram,
                      minTouch: PointerDensity.control,
                      onTap: _pickProgram,
                      child: Icon(CsIcons.folderOpen, size: 18, color: hovered ? tone.ink : tone.mut),
                    ),
                  ),
                ),
              const SizedBox(width: 2),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdd(AppTone tone, S l10n, double height) {
    final ready = ruleText.text.trim().isNotEmpty;
    final primary = ready && !widget.quiet;
    final ink = primary ? tone.onSel : (ready ? tone.ink : tone.mut);
    return Pressable(
      key: const ValueKey('rule-confirm'),
      scale: 0.96,
      focusRadius: const BorderRadius.all(Radius.circular(999)),
      focusColor: primary ? tone.onSel : tone.sel,
      // 没有内容时不能点，样子和次要按钮分得开；在输入框里按回车仍会说还缺什么
      onTap: ready ? _submit : null,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: primary
              ? tone.sel
              : ready
              ? DesktopLook.fill(tone)
              : DesktopLook.disabledFill(tone),
        ),
        child: Container(
          height: height,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Center(
            widthFactor: 1,
            child: CjkLift(
              text: l10n.add,
              fontSize: AppType.s13,
              child: Text(
                l10n.add,
                maxLines: 1,
                style: TextStyle(fontSize: AppType.s13, fontWeight: FontWeight.w700, color: ink),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final height = deskExtent(context, PointerDensity.control);
    final match = ruleMatch;
    final typeLabel = switch (match) {
      final m? => RuleRegistry.rules[m.type]!.getLabel(context),
      null => ruleText.text.trim().isEmpty ? l10n.ruleMatchAuto : l10n.ruleMatchPick,
    };
    final type = Shake(
      signal: _typeShake,
      child: _DropField(
        key: const ValueKey('rule-type'),
        name: l10n.ruleMatchBy,
        value: typeLabel,
        height: height,
        focusNode: _typeFocus,
        error: _needType,
        items: () => _typeItems(l10n),
      ),
    );
    final target = _DropField(
      key: const ValueKey('rule-target'),
      name: l10n.ruleTarget,
      value: shownRuleTarget(l10n, _target, widget.groups),
      height: height,
      items: () => ruleTargetItems(l10n, groups: widget.groups, current: _target, onSelect: _selectTarget),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final scale = scaledExtent(context, 1);
            final room = box.maxWidth / scale;
            final input = Expanded(child: _buildInput(tone, l10n, height));
            final add = _buildAdd(tone, l10n, height);
            const gap = SizedBox(width: 6);
            if (room < 560) {
              return Column(
                children: [
                  Row(children: [input]),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(child: type),
                      gap,
                      Expanded(child: target),
                      gap,
                      add,
                    ],
                  ),
                ],
              );
            }
            return Row(
              children: [
                input,
                gap,
                SizedBox(width: (room < 800 ? 148 : 178) * scale, child: type),
                gap,
                SizedBox(width: (room < 800 ? 104 : 148) * scale, child: target),
                gap,
                add,
              ],
            );
          },
        ),
        // 一直占着这一行：说明换成报错时下面的表格不动
        Container(
          key: const ValueKey('rule-hint'),
          constraints: BoxConstraints(minHeight: deskExtent(context, 31)),
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.symmetric(horizontal: DesktopLook.textIndent, vertical: 4),
          child: _buildHint(tone, l10n),
        ),
      ],
    );
  }
}

/// 一个下拉框：写着现在选的是什么，点开是菜单。
class _DropField extends StatelessWidget {
  const _DropField({
    super.key,
    required this.name,
    required this.value,
    required this.height,
    this.focusNode,
    this.error = false,
    required this.items,
  });

  /// 选的是什么（只读给读屏）。
  final String name;
  final String value;
  final double height;
  final FocusNode? focusNode;

  /// 没选对：一圈红框，和输入框出错时一样。
  final bool error;
  final List<ContextMenuItem> Function() items;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Pressable(
      scale: 1,
      semanticLabel: '$name${S.of(context).a11ySeparator}$value',
      focusNode: focusNode,
      focusRadius: PointerDensity.rowRadius,
      // 出错时拿到焦点（认不出内容时焦点正是给它的）：焦点框也是红的，不把红框盖成深蓝
      focusColor: error ? tone.bad : null,
      onTap: () => showMenuBelow(context, items(), field: true),
      // 线画在上面一层，不占位：框出现时里面的字不动
      child: PixelBorder(
        decoration: BoxDecoration(
          borderRadius: PointerDensity.rowRadius,
          border: error
              ? Border.all(color: tone.bad, width: 2)
              : Border.all(color: DesktopLook.fieldLine(tone)),
        ),
        child: Container(
        height: height,
        padding: const EdgeInsets.only(left: DesktopLook.textIndent, right: 8),
        decoration: BoxDecoration(color: DesktopLook.fill(tone), borderRadius: PointerDensity.rowRadius),
        child: Row(
          children: [
            Expanded(
              child: Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DesktopLook.fieldText(tone),
              ),
            ),
            Icon(CsIcons.expandMore, size: 18, color: tone.mut),
          ],
        ),
      ),
      ),
    );
  }
}
