import 'dart:async';
import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/blocs/append_rules/append_rules_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/mac_scrollbars.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/append_rules/desktop/rule_table.dart';
import 'package:clash_sing_app/src/ui/append_rules/desktop/rule_tool_row.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/original_rule_item.dart';
import 'package:clash_sing_app/src/ui/widgets/full_text_tip.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/bottom_fade.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上的规则页：一行常驻的工具行加规则，下面是表格，去向在行里直接改。
///
/// 选中用这些平台自己的习惯：点一行选中它，Ctrl（macOS 上是 Command）加减，Shift 连选，
/// Delete 删除，Esc 取消；右键是菜单。没有单独的「多选」状态。
class AppendRulesPageDesktop extends StatefulWidget {
  const AppendRulesPageDesktop({super.key, this.profileId, this.inShell = false, this.onScopeChanged});

  /// 数据域：null = 全局规则页，否则为对应订阅的规则页。
  final int? profileId;

  /// 是不是主框架里的那一页（底色由主框架画）；否则是对话框里的一页，有返回键。
  final bool inShell;

  /// 在「全局规则 / 本订阅规则」之间切换。从订阅编辑页进来的那一页只看那一个订阅，不能切。
  final ValueChanged<int?>? onScopeChanged;

  @override
  State<AppendRulesPageDesktop> createState() => _AppendRulesPageDesktopState();
}

class _AppendRulesPageDesktopState extends State<AppendRulesPageDesktop> {
  static const double _edge = DesktopLook.blockEdge;

  final Set<int> _picked = {};

  /// Shift 连选从哪一条开始。
  int? _anchor;

  /// 每一行的焦点，按规则的 id。
  final Map<int, FocusNode> _nodes = {};

  /// 焦点是用鼠标点过来的：不画键盘的焦点框。
  bool _byMouse = false;
  bool _originalOpen = false;

  /// 自带的规则里点开看全部值的是第几条。
  final Set<int> _openOriginals = {};

  final _scroll = ScrollController();

  /// 刚加的那一行：亮一下，看得出加在了哪里。
  int? _flashId;
  Timer? _flashTimer;

  @override
  void didUpdateWidget(AppendRulesPageDesktop old) {
    super.didUpdateWidget(old);
    if (old.profileId != widget.profileId) {
      _picked.clear();
      _anchor = null;
      _originalOpen = false;
      _openOriginals.clear();
    }
  }

  @override
  void dispose() {
    _flashTimer?.cancel();
    _scroll.dispose();
    for (final node in _nodes.values) {
      node.dispose();
    }
    super.dispose();
  }

  FocusNode _nodeOf(int id) => _nodes.putIfAbsent(id, FocusNode.new);

  List<int> get _ids => [for (final e in context.read<AppendRulesCubit>().state.entries) e.id];

  /// 从 [_anchor] 到 [id] 的这一段。
  Iterable<int> _rangeTo(int id) {
    final ids = _ids;
    final from = _anchor == null ? -1 : ids.indexOf(_anchor!);
    final to = ids.indexOf(id);
    if (from < 0) return [id];
    return ids.sublist(math.min(from, to), math.max(from, to) + 1);
  }

  static bool get _toggleKey {
    final keys = HardwareKeyboard.instance;
    return defaultTargetPlatform == TargetPlatform.macOS ? keys.isMetaPressed : keys.isControlPressed;
  }

  void _pick(int id, {bool extend = false, bool toggle = false}) => setState(() {
    if (extend) {
      final range = _rangeTo(id).toList();
      _picked
        ..clear()
        ..addAll(range);
      _anchor ??= id;
      return;
    }
    if (toggle) {
      if (!_picked.remove(id)) _picked.add(id);
    } else {
      _picked
        ..clear()
        ..add(id);
    }
    _anchor = id;
  });

  void _clearPicked() => setState(() {
    _picked.clear();
    _anchor = null;
  });

  void _onRowTap(int id) {
    final node = _nodeOf(id);
    // 用键盘（回车、空格）触发时焦点本来就在这一行，焦点框留着
    if (!node.hasFocus) _byMouse = true;
    node.requestFocus();
    _pick(id, extend: HardwareKeyboard.instance.isShiftPressed, toggle: _toggleKey);
  }

  /// 键盘焦点在哪一行。
  int? get _focused {
    for (final id in _ids) {
      if (_nodes[id]?.hasFocus ?? false) return id;
    }
    return null;
  }

  void _focusRow(int id) {
    final node = _nodeOf(id);
    node.requestFocus();
    // 那一行滚远了、还没建出来：先滚到它那里，建出来时焦点落上去
    if (node.context == null || !node.context!.mounted) unawaited(_reveal(id));
    if (node.context case final row? when row.mounted) {
      Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
    }
  }

  /// 加好了一条：滚到它那一行（它在本层最后），亮一下。焦点留在输入框，接着加下一条。
  void _onAdded(AppendRuleEntry entry) {
    // 亮一下读屏看不到：播一句加好了什么
    SemanticsService.sendAnnouncement(
      View.of(context),
      S.of(context).a11yRuleAdded(entry.value),
      Directionality.of(context),
    );
    setState(() => _flashId = entry.id);
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(seconds: 1), () {
      if (mounted) setState(() => _flashId = null);
    });
    _reveal(entry.id);
  }

  /// 把 [id] 那一行滚进来。列表是用到才建的：那一行还没建出来时先按行高跳到大致的位置，下一帧再对准。
  Future<void> _reveal(int id) async {
    for (var tries = 0; tries < 3; tries++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scroll.hasClients) return;
      if (_nodes[id]?.context case final row? when row.mounted) {
        Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        Scrollable.ensureVisible(row, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart);
        return;
      }
      final index = _ids.indexOf(id);
      if (index < 0) return;
      final position = _scroll.positions.last;
      // 行高只是最少这么高（有说明的行更高）：跳过去没建出来，就再往下翻一屏
      final guess = tries == 0
          ? index * deskExtent(context, RuleTableRow.minHeight)
          : position.pixels + position.viewportDimension;
      position.jumpTo(guess.clamp(position.minScrollExtent, position.maxScrollExtent));
    }
  }

  void _enterTable() {
    final first = _ids.firstOrNull;
    if (first == null) return;
    _focusRow(first);
    _pick(first);
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (_byMouse &&
        (key == LogicalKeyboardKey.tab || key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown)) {
      setState(() => _byMouse = false);
    }
    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown) {
      final focused = _focused;
      if (focused == null) return KeyEventResult.ignored;
      final ids = _ids;
      final next = ids.indexOf(focused) + (key == LogicalKeyboardKey.arrowUp ? -1 : 1);
      if (next < 0 || next >= ids.length) return KeyEventResult.ignored;
      final extend = HardwareKeyboard.instance.isShiftPressed;
      // Tab 移进来时还没有起点：从焦点所在的这一行开始连选
      if (extend && !ids.contains(_anchor)) _anchor = focused;
      _focusRow(ids[next]);
      _pick(ids[next], extend: extend);
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    // Mac 键盘上的「删除」键是退格
    if (key == LogicalKeyboardKey.delete ||
        (key == LogicalKeyboardKey.backspace && defaultTargetPlatform == TargetPlatform.macOS)) {
      final ids = _shownPicked;
      if (ids.isNotEmpty) {
        _confirmDelete(ids, byKey: true);
      } else if (_focused case final id? when !_byMouse) {
        // 没有选中的：删焦点框所在的那一行。鼠标点过来的焦点不画框，看不见是哪一行，不删
        _confirmDelete({id}, byKey: true);
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape && _picked.isNotEmpty) {
      _clearPicked();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyA && _toggleKey) {
      setState(() => _picked.addAll(_ids));
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// 选中的、还在列表里的（别处删掉的不算）。
  Set<int> get _shownPicked => {
    for (final id in _ids)
      if (_picked.contains(id)) id,
  };

  /// 删掉 [gone] 以后焦点去哪一行：同一个位置的那一行，后面没有了就是上一行。
  /// 焦点不在要删的行上时是 null：它不会丢，不用动。
  int? _focusAfter(Set<int> gone) {
    final ids = _ids;
    // 从菜单里选的时候焦点还没从菜单回来：看这一页记着的是哪一行
    final at = ids.indexWhere((id) {
      final node = _nodes[id];
      return node != null && gone.contains(id) && node.enclosingScope?.focusedChild == node;
    });
    if (at < 0) return null;
    bool stays(int id) => !gone.contains(id);
    return ids.skip(at).where(stays).firstOrNull ?? ids.take(at).where(stays).lastOrNull;
  }

  /// [byKey] 是按删除键来的：删完焦点所在的那一行要画焦点框。别的来法照原来的：原来画着就接着画。
  Future<void> _confirmDelete(Set<int> ids, {bool byKey = false}) async {
    // await 之前取好 Cubit，避免跨异步间隙用 context
    final cubit = context.read<AppendRulesCubit>();
    final l10n = S.of(context);
    final next = _focusAfter(ids);
    final byMouse = _byMouse && !byKey;
    final ok = await showConfirmSheet(
      context,
      title: l10n.confirmDelete,
      message: ids.length == 1 ? l10n.confirmDeleteRule : l10n.confirmDeleteRules(ids.length),
      confirmLabel: l10n.delete,
      destructive: true,
    );
    if (!ok) return;
    await cubit.deleteMany(ids);
    if (!mounted) return;
    setState(() => _picked.removeAll(ids));
    if (next == null) return;
    // 等少了几行的列表排好：往上移的行是重新建的，先给焦点的话新建的那一份不画焦点框；
    // 要不要滚也得看移过以后的位置
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    setState(() => _byMouse = byMouse);
    _focusRow(next);
  }

  /// 标题。有改动等着重新连接时，提示和按钮在它右边，下面的内容不动。
  Widget _buildTitle(AppTone tone, S l10n, {required bool pending}) {
    final canSwitch = widget.onScopeChanged != null;
    return LayoutBuilder(
      builder: (context, box) => ConstrainedBox(
        // 「重新连接」出现前后一样高
        constraints: BoxConstraints(minHeight: math.max(40, deskExtent(context, PointerDensity.control))),
        child: PageTitle(
          // 在侧栏的框架里和侧栏那一项同一个词
          title: widget.inShell
              ? l10n.navRules
              : canSwitch
              ? l10n.appendRules
              : (widget.profileId == null ? l10n.appendRulesGlobalTitle : l10n.appendRulesProfileTitle),
          leading: widget.inShell
              ? null
              : RoundIconButton(
                  icon: CsIcons.arrowBack,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onTap: () => Navigator.of(context).maybePop(),
                ),
          actions: [
            if (pending)
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * 0.66),
                child: Semantics(
                  liveRegion: true,
                  child: Row(
                    key: const ValueKey('rules-pending'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          l10n.rulesPendingReconnect,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: TextStyle(fontSize: AppType.s12, fontWeight: FontWeight.w600, color: tone.ink),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // 这一页唯一要人去点的动作：深蓝底
                      Capsule(
                        key: const ValueKey('rules-reconnect'),
                        size: CapsuleSize.action,
                        color: tone.sel,
                        onTap: context.read<AppendRulesCubit>().reconnect,
                        child: CapsuleLabel(l10n.reconnect, size: CapsuleSize.action, color: tone.onSel),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  static const _scopeLabel = TextStyle(fontSize: AppType.s13, fontWeight: FontWeight.w700);

  /// 一段标签的字排出来多宽。
  double _labelWidth(String text) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: Theme.of(context).textTheme.labelLarge!.merge(_scopeLabel)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  /// [profileName] 是当前订阅的名字，写在「本订阅规则」后面：有几个订阅时看得出是哪一个。
  Widget _buildScope(S l10n, int currentProfileId, String? profileName) {
    final names = [
      l10n.appendRulesGlobalTitle,
      profileName == null ? l10n.appendRulesProfileTitle : '${l10n.appendRulesProfileTitle} · $profileName',
    ];
    // 不在块里的字：两边都停在字的边线上，和下面的说明、表头对齐
    final note = Padding(
      padding: const EdgeInsets.symmetric(horizontal: DesktopLook.textEdge - DesktopLook.blockEdge),
      child: Text(
        l10n.appendRulesOrderNote,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: AppType.s12, height: 1.35, color: AppTone.of(context).mut),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        // 名字长时「本订阅规则」这一格截断，鼠标停着看全名：最宽到放下「全局规则」以后剩下的，再宽也不超过 320
        final room = math.min(
          box.maxWidth - _labelWidth(names[0]) - SegmentCell.pad * 4 - 2,
          320 * MediaQuery.textScalerOf(context).scale(1),
        );
        final strip = SlideStrip(
          key: const ValueKey('rule-scope'),
          count: names.length,
          selected: widget.profileId == null ? 0 : 1,
          gap: 2,
          minTouchHeight: PointerDensity.control,
          onSelect: (i) => widget.onScopeChanged!(i == 0 ? null : currentProfileId),
          labelOf: (i) => names[i],
          itemBuilder: (context, i, selected) {
            final label = CjkLift(
              text: names[i],
              fontSize: AppType.s13,
              child: Text(names[i], maxLines: 1, overflow: TextOverflow.ellipsis, style: _scopeLabel),
            );
            return SegmentCell(
              child: i == 0
                  ? label
                  : ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: math.max(0, room)),
                      child: FullTextTip(message: names[i], child: label),
                    ),
            );
          },
        );
        // 窗口窄、字号大：旁边放不下这一句，写到下一行
        if (box.maxWidth < 400 * MediaQuery.textScalerOf(context).scale(1)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [strip, const SizedBox(height: 4), note],
          );
        }
        // 订阅名长、英文的说明长：一行放不下时说明也写到下一行
        return Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          // 切换只占自己的宽度
          children: [
            Row(mainAxisSize: MainAxisSize.min, children: [strip]),
            note,
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppendRulesCubit>().state;
    final cubit = context.read<AppendRulesCubit>();
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    final currentProfileId = widget.onScopeChanged == null
        ? 0
        : context.select<ProfileCubit, int>((c) => c.state.profileId);
    final profileName = widget.onScopeChanged == null
        ? null
        : context.select<SubscriptionItemCubit, String?>((c) => c.state.entryOf(currentProfileId)?.profile?.name);
    final entries = state.entries;
    final picked = {
      for (final e in entries)
        if (_picked.contains(e.id)) e.id,
    };
    final originalRows = originalRowsOf(state.originalRules);
    return Scaffold(
      backgroundColor: widget.inShell ? Colors.transparent : tone.page,
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) {
            const inset = EdgeInsets.symmetric(horizontal: _edge);
            final columns = RuleColumns.of(context, box.maxWidth - _edge * 2);
            return ValueListenableBuilder<bool>(
              valueListenable: cubit.pendingReconnect,
              builder: (context, pending, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 标题、范围、输入行（连同下面的说明）、表格：层与层之间都是 DesktopLook.layerGap
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      _edge - PageTitle.edgeInset,
                      12,
                      _edge - PageTitle.edgeInset,
                      DesktopLook.layerGap,
                    ),
                    child: _buildTitle(tone, l10n, pending: pending),
                  ),
                  // 范围：全局规则对所有订阅生效，本订阅规则只对当前订阅生效
                  if (currentProfileId > 0)
                    Padding(
                      padding: inset.add(const EdgeInsets.only(bottom: DesktopLook.layerGap)),
                      child: KeyedSubtree(
                        key: const ValueKey('rule-scope-block'),
                        child: _buildScope(l10n, currentProfileId, profileName),
                      ),
                    ),
                  Padding(
                    padding: inset,
                    child: RuleToolRow(
                      profileId: widget.profileId,
                      groups: state.groups,
                      quiet: pending,
                      onAdded: (entry) {
                        // 新加的一条排在本层最后、最后才生效：表格里也画在最后
                        cubit.afterAdd(entry, atEnd: true);
                        if (mounted) _onAdded(entry);
                        // 未连接时自动生效；已连接时等用户点「重新连接」
                        cubit.applyAppendRules();
                      },
                      onArrowDown: _enterTable,
                    ),
                  ),
                  Expanded(child: _buildTable(state, picked, originalRows, inset, columns)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// 放不下时滚动条一直显示（不只在滚动、悬停时；Mac 上照系统设置）：字号调大、窗口小时最后一行被下沿切开，
  /// 看得出下面还有；Mac 上靠下沿渐隐。用列表自己的 key：换范围时外面的 AnimatedSwitcher 靠它淡入新列表。
  Widget _barAlways(Widget list) => ScrollbarTheme(
    key: list.key,
    data: ScrollbarTheme.of(context).copyWith(thumbVisibility: overflowThumbVisibility),
    child: BottomFade.onMac(child: list),
  );

  Widget _buildTable(
    AppendRulesState state,
    Set<int> picked,
    List<OriginalRuleRow> originalRows,
    EdgeInsetsGeometry inset,
    RuleColumns columns,
  ) {
    final cubit = context.read<AppendRulesCubit>();
    final entries = state.entries;
    bool isPicked(int i) => i >= 0 && i < entries.length && picked.contains(entries[i].id);
    Widget row(AppendRuleEntry entry, int i) => RuleTableRow(
      key: ValueKey('user-rule-${entry.id}'),
      entry: entry,
      groups: state.groups,
      columns: columns,
      focusNode: _nodeOf(entry.id),
      showFocus: !_byMouse,
      picked: isPicked(i),
      flash: _flashId == entry.id,
      joinTop: isPicked(i - 1),
      joinBottom: isPicked(i + 1),
      // 在选中的几条上点右键：菜单是对这几条的
      pickedCount: isPicked(i) ? picked.length : 1,
      onTap: () => _onRowTap(entry.id),
      onSecondaryDown: () {
        if (!picked.contains(entry.id)) _pick(entry.id);
      },
      onTarget: (target) => cubit.setTarget(entry.id, target),
      onDelete: () => _confirmDelete({entry.id}),
      onDeletePicked: () => _confirmDelete(picked),
    );
    return Focus(
      // 只收键：自己不接焦点，也不在 Tab 的顺序里
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      onFocusChange: (focused) {
        if (focused || !_byMouse) return;
        // 只是上面开了菜单、对话框：关上以后焦点还回到这一行，不算走开
        if (_nodes.containsValue(FocusScope.of(context, createDependency: false).focusedChild)) return;
        // 下次再用键盘走进来时要画焦点框
        setState(() => _byMouse = false);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: inset.add(const EdgeInsets.only(top: DesktopLook.layerGap)),
            child: RuleTableHeader(
              columns: columns,
              pickedCount: picked.length,
              onClear: _clearPicked,
              onDelete: () => _confirmDelete(picked),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              // 点空白处取消选中
              onTap: picked.isEmpty ? null : _clearPicked,
              // 换范围时，列表淡入。加减规则不重建列表，滚动位置不动
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
                reverseDuration: Duration.zero,
                child: _barAlways(CustomScrollView(
                  key: ValueKey('rules-${widget.profileId}'),
                  controller: _scroll,
                  slivers: [
                    if (entries.isEmpty)
                      SliverPadding(
                        padding: inset,
                        sliver: const SliverToBoxAdapter(child: RulesEmpty()),
                      ),
                    SliverPadding(
                      padding: inset,
                      sliver: SliverList.builder(
                        itemCount: entries.length,
                        itemBuilder: (context, i) => row(entries[i], i),
                      ),
                    ),
                    // 配置自带的规则：平时只有一行，点开才列出来。不是订阅写的就写明是 App 的
                    if (originalRows.isNotEmpty) ...[
                      SliverPadding(
                        padding: inset,
                        sliver: SliverToBoxAdapter(
                          child: OriginalRulesHeader(
                            count: originalRows.length,
                            appDefault: state.appDefault,
                            open: _originalOpen,
                            onTap: () => setState(() {
                              _originalOpen = !_originalOpen;
                              _openOriginals.clear();
                            }),
                          ),
                        ),
                      ),
                      if (_originalOpen)
                        SliverPadding(
                          padding: inset,
                          sliver: SliverList.builder(
                            itemCount: originalRows.length,
                            itemBuilder: (context, i) => OriginalRuleTableRow(
                              row: originalRows[i],
                              columns: columns,
                              open: _openOriginals.contains(i),
                              onTap: () => setState(() {
                                if (!_openOriginals.remove(i)) _openOriginals.add(i);
                              }),
                            ),
                          ),
                        ),
                    ],
                    const SliverToBoxAdapter(child: SizedBox(height: 16)),
                  ],
                )),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
