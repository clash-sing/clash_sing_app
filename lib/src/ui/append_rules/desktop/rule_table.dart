import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/append_rules/desktop/rule_target_menu.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/original_rule_item.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart';

/// 一行多高（默认字号下，见 [deskExtent]）。行与行之间没有缝，和节点列表一行加一道缝一样高。
const double _rowHeight = 42;

/// 表格的列宽：内容占剩下的，匹配方式和去向固定，最右边留给删除键。表头和每一行用同一份。
/// 窄得放不下三列时没有匹配方式这一列，它写在内容下面。
class RuleColumns {
  const RuleColumns({required this.type, required this.target, required this.remove});

  /// [width] 是表格多宽。字号放大时列跟着放宽。
  factory RuleColumns.of(BuildContext context, double width) {
    final scale = scaledExtent(context, 1);
    final (type, target) = switch (width / scale) {
      >= 800 && final w => (190 + DesktopLook.extraColumn(w, 0.2), 170 + DesktopLook.extraColumn(w, 0.15)),
      >= 560 => (140.0, 130.0),
      >= 460 => (134.0, 96.0),
      _ => (null, 100.0),
    };
    return RuleColumns(type: type == null ? null : type * scale, target: target * scale, remove: 28);
  }

  /// null 是不单独成列。
  final double? type;
  final double target;
  final double remove;

  /// 去向的字左边留出的宽度：那一格是个按钮，鼠标停着时的底色从这里开始。
  static const double targetInset = 8;

  /// [note] 是内容下面的一行说明。
  Widget layout({
    required Widget content,
    required Widget type,
    required Widget target,
    Widget? note,
    Widget? remove,
  }) => Row(
    children: [
      Expanded(
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: this.type == null || note != null ? 6 : 0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [content, if (this.type == null) type, ?note],
          ),
        ),
      ),
      const SizedBox(width: 12),
      if (this.type case final width?) SizedBox(width: width - 12 - targetInset, child: type),
      SizedBox(width: this.target + targetInset - 4, child: target),
      const SizedBox(width: 4),
      SizedBox(width: this.remove, child: remove),
    ],
  );
}

/// 表头。有选中的行时换成「已选几条」和对它们的动作，高度不变，表格不动。
class RuleTableHeader extends StatelessWidget {
  const RuleTableHeader({
    super.key,
    required this.columns,
    required this.pickedCount,
    required this.onClear,
    required this.onDelete,
  });

  final RuleColumns columns;
  final int pickedCount;
  final VoidCallback onClear;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final style = TextStyle(fontSize: AppType.s11, fontWeight: FontWeight.w400, color: tone.mut);
    Widget action(String key, String label, Color ink, VoidCallback onTap) => HoverBuilder(
      builder: (context, hovered) => Pressable(
        key: ValueKey(key),
        scale: 0.96,
        hoverDim: false,
        focusRadius: const BorderRadius.all(Radius.circular(999)),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: hovered ? DesktopLook.fill(tone) : DesktopLook.fill(tone).withValues(alpha: 0),
          ),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: TextStyle(fontSize: AppType.s12, fontWeight: FontWeight.w700, color: ink),
            ),
          ),
        ),
      ),
    );
    return SizedBox(
      height: deskExtent(context, 33),
      child: pickedCount > 0
          ? Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Row(
                key: const ValueKey('rules-selection'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          l10n.rulesSelectedCount(pickedCount),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: AppType.s12, fontWeight: FontWeight.w700, color: tone.ink),
                        ),
                      ),
                    ),
                  ),
                  action('rules-deselect', l10n.rulesClearSelection, tone.ink, onClear),
                  action('rules-delete-selected', l10n.delete, tone.bad, onDelete),
                ],
              ),
            )
          // 每一行读的已经是「内容，匹配方式，去向」：表头只给看的人
          : ExcludeSemantics(
              child: Padding(
                key: const ValueKey('rules-header'),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: columns.layout(
                  content: Text(l10n.ruleContent, style: style),
                  type: columns.type == null
                      ? const SizedBox()
                      : Text(l10n.ruleMatchBy, maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
                  target: Padding(
                    padding: const EdgeInsets.only(left: RuleColumns.targetInset),
                    child: Text(l10n.ruleTarget, style: style),
                  ),
                ),
              ),
            ),
    );
  }
}

/// 自己加的一条规则：内容、匹配方式、去向（点它直接换）。鼠标停着时右边出删除键。
class RuleTableRow extends StatefulWidget {
  const RuleTableRow({
    super.key,
    required this.entry,
    required this.groups,
    required this.columns,
    required this.focusNode,
    required this.showFocus,
    required this.picked,
    this.flash = false,
    required this.joinTop,
    required this.joinBottom,
    required this.pickedCount,
    required this.onTap,
    required this.onSecondaryDown,
    required this.onTarget,
    required this.onDelete,
    required this.onDeletePicked,
  });

  final AppendRuleEntry entry;
  final RuleGroups? groups;
  final RuleColumns columns;
  final FocusNode focusNode;

  /// 焦点在这一行时画不画框（用鼠标点过来的不画）。
  final bool showFocus;
  final bool picked;

  /// 刚加的这一行：用选中的底色亮一下（不算选中），褪掉时淡出。
  final bool flash;

  /// 一行最少多高（有说明的行更高）。
  static const double minHeight = _rowHeight;

  /// 上面、下面紧挨着的那一行也选中了：连成一块。
  final bool joinTop;
  final bool joinBottom;

  /// 这一行在选中的里面时，一共选中了几条；不在时是 1。
  final int pickedCount;
  final VoidCallback onTap;
  final VoidCallback onSecondaryDown;
  final ValueChanged<String> onTarget;
  final VoidCallback onDelete;
  final VoidCallback onDeletePicked;

  @override
  State<RuleTableRow> createState() => _RuleTableRowState();
}

class _RuleTableRowState extends State<RuleTableRow> with AutomaticKeepAliveClientMixin {
  /// 键盘焦点在这一行（确认框开着时，关掉以后要回到这一行）：滚远了也不拆掉。拆掉的话焦点丢到表格
  /// 外面，删除、取消选中、上下键都没有反应。
  @override
  bool get wantKeepAlive => widget.focusNode.enclosingScope?.focusedChild == widget.focusNode;

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(updateKeepAlive);
  }

  @override
  void didUpdateWidget(RuleTableRow old) {
    super.didUpdateWidget(old);
    if (old.focusNode == widget.focusNode) return;
    old.focusNode.removeListener(updateKeepAlive);
    widget.focusNode.addListener(updateKeepAlive);
    updateKeepAlive();
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(updateKeepAlive);
    super.dispose();
  }

  /// 去向的菜单开着：鼠标已经在菜单上了，这一行仍是停着的样子，看得出在改哪一条。
  bool _menuOpen = false;

  Future<void> _openTargets(BuildContext anchor, S l10n) async {
    setState(() => _menuOpen = true);
    await showMenuBelow(
      anchor,
      ruleTargetItems(l10n, groups: widget.groups, current: widget.entry.target, onSelect: widget.onTarget),
    );
    if (mounted) setState(() => _menuOpen = false);
  }

  List<ContextMenuItem> _menu(S l10n) {
    if (widget.pickedCount > 1) {
      return [ContextMenuItem(label: l10n.delete, destructive: true, onSelected: widget.onDeletePicked)];
    }
    return [
      ...ruleTargetItems(l10n, groups: widget.groups, current: widget.entry.target, onSelect: widget.onTarget),
      ContextMenuItem(
        label: l10n.copyRuleValue,
        divider: true,
        onSelected: () => copyText(context, widget.entry.value),
      ),
      ContextMenuItem(label: l10n.delete, divider: true, destructive: true, onSelected: widget.onDelete),
    ];
  }

  Widget _buildTarget(AppTone tone, S l10n, String label, {required bool active}) => ExcludeFocus(
    // 一行只停一次 Tab：键盘从右键菜单（Shift+F10）里换去向
    child: Builder(
      builder: (anchor) => HoverBuilder(
        builder: (context, hovered) => Pressable(
          key: const ValueKey('rule-row-target'),
          scale: 1,
          hoverDim: false,
          onTap: () => _openTargets(anchor, l10n),
          child: Container(
            height: deskExtent(context, PointerDensity.readout),
            padding: const EdgeInsets.only(left: RuleColumns.targetInset, right: 4),
            decoration: BoxDecoration(
              borderRadius: PointerDensity.rowRadius,
              // 选中的行底色就是 fill：这一格停着时用再深一点的
              color: !(hovered || _menuOpen)
                  ? tone.ink.withValues(alpha: 0)
                  : tone.ink.withValues(alpha: widget.picked ? 0.10 : 0.08),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: FullTextTip(
                    message: label,
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppType.s13, fontWeight: FontWeight.w400, color: tone.ink),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(CsIcons.expandMore, size: 18, color: active ? tone.ink : tone.mut),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final entry = widget.entry;
    final type = RuleRegistry.rules[entry.ruleType]?.getLabel(context) ?? entry.ruleType.toUpperCase();
    final target = shownRuleTarget(l10n, entry.target, widget.groups);
    // 指定的组订阅里没有了：实际走默认代理组，下面写一行原因
    final note = isRuleGroupMissing(entry.target, widget.groups)
        ? l10n.ruleGroupMissing(displayNodeName(ruleTargetGroup(entry.target)!))
        : null;
    const square = Radius.zero;
    final round = PointerDensity.rowRadius.topLeft;
    final radius = BorderRadius.vertical(
      top: widget.picked && widget.joinTop ? square : round,
      bottom: widget.picked && widget.joinBottom ? square : round,
    );
    final menu = _menu(l10n);
    return Listener(
      onPointerDown: (event) {
        // 点右键先选中这一行：菜单开着时看得出是对哪一条的
        if (event.buttons == kSecondaryMouseButton) widget.onSecondaryDown();
      },
      child: ContextMenuRegion(
        items: menu,
        child: HoverBuilder(
          builder: (context, hovered) {
            final active = hovered || _menuOpen;
            return Pressable(
              scale: 1,
              hoverDim: false,
              focusNode: widget.focusNode,
              focusRadius: radius,
              focusColor: widget.showFocus ? tone.sel : tone.sel.withValues(alpha: 0),
              selected: widget.picked,
              semanticLabel: [entry.value, type, l10n.a11yRuleTarget(target), ?note].join(l10n.a11ySeparator),
              customSemanticsActions: contextMenuSemanticsActions(menu),
              onTap: widget.onTap,
              child: AnimatedContainer(
                key: const ValueKey('rule-row-flash'),
                // 亮起来一下到位；褪掉时淡出，减少动态效果开着时直接褪掉
                duration: widget.flash || MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
                decoration: BoxDecoration(
                  borderRadius: radius,
                  color: DesktopLook.selectedFill(tone).withValues(alpha: widget.flash ? null : 0),
                ),
                child: Container(
                  constraints: BoxConstraints(minHeight: deskExtent(context, _rowHeight)),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    color: widget.picked
                        ? DesktopLook.selectedFill(tone)
                        : active
                        ? DesktopLook.hover(tone)
                        : DesktopLook.hover(tone).withValues(alpha: 0),
                  ),
                  child: widget.columns.layout(
                    content: FullTextTip(
                      message: entry.value,
                      child: Text(
                        entry.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: AppType.s13,
                          fontWeight: widget.picked ? FontWeight.w700 : FontWeight.w400,
                          color: widget.picked ? tone.sel : tone.ink,
                        ),
                      ),
                    ),
                    note: note == null
                        ? null
                        : Text(
                            note,
                            style: TextStyle(fontSize: AppType.s11, color: tone.mut),
                          ),
                    type: Text(
                      type,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppType.s12, color: tone.mut),
                    ),
                    target: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: _buildTarget(tone, l10n, target, active: active),
                    ),
                    remove: active ? _DeleteButton(onTap: widget.onDelete) : null,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DeleteButton extends StatelessWidget {
  const _DeleteButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    // 键盘用 Delete 键；读屏用这一行的自定义操作
    return ExcludeFocus(
      child: Tooltip(
        message: S.of(context).delete,
        excludeFromSemantics: true,
        child: HoverBuilder(
          builder: (context, hovered) => Pressable(
            scale: 0.92,
            hoverDim: false,
            onTap: onTap,
            child: SizedBox(height: 28, child: Icon(CsIcons.delete, size: 18, color: hovered ? tone.bad : tone.mut)),
          ),
        ),
      ),
    );
  }
}

/// 还没有自己加的规则。
class RulesEmpty extends StatelessWidget {
  const RulesEmpty({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey('rules-empty'),
    padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
    child: Text(
      // macOS 不能按程序匹配（见 RuleRegistry.selectable）
      defaultTargetPlatform == TargetPlatform.macOS ? S.of(context).rulesEmptyNoApps : S.of(context).rulesEmpty,
      style: TextStyle(fontSize: AppType.s13, height: 1.45, color: AppTone.of(context).mut),
    ),
  );
}

/// 配置自带的规则那一组的标题：写明来源和条数，点一下展开、收起。
class OriginalRulesHeader extends StatelessWidget {
  const OriginalRulesHeader({
    super.key,
    required this.count,
    required this.appDefault,
    required this.open,
    required this.onTap,
  });

  final int count;

  /// 是 App 的默认规则，不是订阅写的。
  final bool appDefault;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final title = appDefault ? l10n.appDefaultRules(count) : l10n.builtInRulesCount(count);
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(border: Border(top: DesktopLook.sheetLine(tone))),
      child: HoverBuilder(
        builder: (context, hovered) => Pressable(
          key: const ValueKey('original-rules'),
          scale: 1,
          hoverDim: false,
          expanded: open,
          focusRadius: PointerDensity.rowRadius,
          semanticLabel: [title, if (appDefault) l10n.appDefaultRulesNote].join(l10n.a11ySeparator),
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minHeight: deskExtent(context, PointerDensity.row)),
            padding: const EdgeInsets.fromLTRB(DesktopLook.textIndent - 4, 4, DesktopLook.textIndent, 4),
            decoration: BoxDecoration(
              borderRadius: PointerDensity.rowRadius,
              color: hovered ? DesktopLook.hover(tone) : DesktopLook.hover(tone).withValues(alpha: 0),
            ),
            child: Row(
              children: [
                // 合着时朝右，展开时朝下
                AnimatedRotation(
                  turns: open ? 0 : -0.25,
                  duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.press,
                  child: Icon(CsIcons.expandMore, size: 18, color: tone.mut),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontSize: AppType.s13, fontWeight: FontWeight.w700, color: tone.ink),
                      ),
                      if (appDefault)
                        Text(
                          l10n.appDefaultRulesNote,
                          style: TextStyle(fontSize: AppType.s11, height: 1.45, color: tone.mut),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 配置自带的一条规则：和上面同样的三列，只能看。点一下列出全部的值。
class OriginalRuleTableRow extends StatelessWidget {
  const OriginalRuleTableRow({
    super.key,
    required this.row,
    required this.columns,
    required this.open,
    required this.onTap,
  });

  final OriginalRuleRow row;
  final RuleColumns columns;

  /// 列出全部的值。由页面记着：行滚远了会拆掉，放在行里的话再回来就合上了。
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    // 「是不是局域网地址」这种开关型的规则没有值：名字写在内容里
    final lan = row.type == 'ip_is_private';
    final values = !lan
        ? row.values
        : [row.values.first == 'true' ? l10n.ruleLabelIpIsPrivate : '${l10n.ruleLabelIpIsPrivate} · ${l10n.no}'];
    final type = lan ? l10n.ruleGroupAddresses : row.typeLabel(context);
    final text = open ? ruleValuesText(l10n, values) : ruleValuesSummary(l10n, values);
    final target = row.targetLabel(l10n);
    return HoverBuilder(
      builder: (context, hovered) => Pressable(
        scale: 1,
        hoverDim: false,
        expanded: open,
        focusRadius: PointerDensity.rowRadius,
        semanticLabel: [
          text.replaceAll('\n', l10n.a11ySeparator),
          type,
          l10n.a11yRuleTarget(target),
        ].join(l10n.a11ySeparator),
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: deskExtent(context, _rowHeight)),
          padding: EdgeInsets.symmetric(horizontal: 10, vertical: open ? 9 : 0),
          decoration: BoxDecoration(
            borderRadius: PointerDensity.rowRadius,
            color: hovered || open ? DesktopLook.hover(tone) : DesktopLook.hover(tone).withValues(alpha: 0),
          ),
          child: columns.layout(
            content: Text(
              text,
              maxLines: open ? null : 1,
              overflow: open ? TextOverflow.visible : TextOverflow.ellipsis,
              style: TextStyle(fontSize: AppType.s13, height: open ? 1.5 : null, color: tone.ink),
            ),
            type: Text(
              type,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: AppType.s12, color: tone.mut),
            ),
            target: Padding(
              padding: const EdgeInsets.only(left: RuleColumns.targetInset),
              child: FullTextTip(
                message: displayNodeName(target),
                child: Text(
                  displayNodeName(target),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppType.s13, color: tone.mut),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
