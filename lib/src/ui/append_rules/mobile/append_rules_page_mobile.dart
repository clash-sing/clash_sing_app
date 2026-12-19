import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/theme/design_scale.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/selection.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/capsule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/unfold.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/append_rules/mobile/original_rule_item.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:clash_sing_app/src/blocs/append_rules/append_rules_cubit.dart';

import 'add_rule_inline.dart';
import 'user_rule_item.dart';

class AppendRulesPageMobile extends StatefulWidget {
  const AppendRulesPageMobile({
    super.key,
    this.profileId,
    this.inShell = false,
    this.onScopeChanged,
  });

  /// 数据域：null = 全局规则页，否则为对应订阅的规则页。
  final int? profileId;

  /// 是不是主框架里的那一页（底色由主框架画，底部有悬浮栏）。手机上规则页不在底部栏里，
  /// 这种情况只会出现在从宽屏带过来的状态。
  final bool inShell;

  /// 在「全局规则 / 本订阅规则」之间切换。从设置页进来的那一页（和主框架里的那一页）能切；
  /// 从订阅编辑页进来的不能。
  final ValueChanged<int?>? onScopeChanged;

  @override
  State<AppendRulesPageMobile> createState() => _AppendRulesPageMobileState();
}

class _AppendRulesPageMobileState extends State<AppendRulesPageMobile> {
  int? get profileId => widget.profileId;
  bool get inShell => widget.inShell;
  ValueChanged<int?>? get onScopeChanged => widget.onScopeChanged;

  /// 「添加规则」的表单是不是展开着。展开时它自己收了尾（去向三格下边是大圆角，后面隔着
  /// 「取消」「添加」），下面自己加的规则是另一组：第一条按一组的开头取圆角。
  bool _formOpen = false;

  /// 多选删除：是不是在多选，选中了哪几条。
  bool _selecting = false;
  final Set<int> _picked = {};

  void _setSelecting(bool on) => setState(() {
    _selecting = on;
    _picked.clear();
  });

  @override
  void didUpdateWidget(AppendRulesPageMobile oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 换了范围：表单换成新的一个（key 带着数据域），是收着的；多选也退出
    if (oldWidget.profileId != widget.profileId) {
      _formOpen = false;
      _selecting = false;
      _picked.clear();
    }
  }

  Widget _pill(String label, VoidCallback? onTap, {Key? key, Color? ink}) {
    final tone = AppTone.of(context);
    return Capsule(
      key: key,
      size: CapsuleSize.action,
      color: tone.card,
      onTap: onTap,
      child: CapsuleLabel(label, size: CapsuleSize.action, color: onTap == null ? tone.mut : (ink ?? tone.ink)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rulesState = context.watch<AppendRulesCubit>().state;
    final l10n = S.of(context);
    final tone = AppTone.of(context);
    final cubit = context.read<AppendRulesCubit>();
    // 能切范围的那一页才需要知道当前订阅
    final currentProfileId = onScopeChanged == null
        ? 0
        : context.select<ProfileCubit, int>((c) => c.state.profileId);
    final canSwitch = onScopeChanged != null && currentProfileId > 0;
    final entries = rulesState.entries;
    // 选中的只算还在列表里的（别处删掉的不算）
    final picked = {
      for (final e in entries)
        if (_picked.contains(e.id)) e.id,
    };
    final allPicked = entries.isNotEmpty && picked.length == entries.length;
    // 配置自带的规则可能有几千个值：按列表对象缓存，别的原因重建时不重算
    final originalRows = _rowsCache[rulesState.originalRules] ??= [
      for (final rule in rulesState.originalRules) ...originalRuleRows(rule),
    ];
    return Scaffold(
      backgroundColor: inShell ? Colors.transparent : tone.page,
      body: MobileContent(child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14 - PageTitle.edgeInset, 12, 14 - PageTitle.edgeInset, 6),
              child: PageTitle(
                // 标题按数据域切换：全局规则页 / 本订阅规则页
                // 能切范围的那一页叫「附加规则」，范围由下面的切换表示；
                // 单独打开的页按数据域写标题
                title: inShell || onScopeChanged != null
                    ? l10n.appendRules
                    : (profileId == null
                          ? l10n.appendRulesGlobalTitle
                          : l10n.appendRulesProfileTitle),
                leading: inShell
                    ? null
                    : RoundIconButton(
                        icon: CsIcons.arrowBack,
                        tooltip: MaterialLocalizations.of(context)
                            .backButtonTooltip,
                        onTap: () => Navigator.of(context).maybePop(),
                      ),
                // 多选删除的入口：有两条以上自己加的规则才出（一条时单条删除就够）。
                // 多选时它是「完成」
                actions: [
                  if (_selecting || entries.length >= 2)
                    Capsule(
                      key: const ValueKey('rules-select'),
                      size: CapsuleSize.header,
                      color: tone.card,
                      onTap: () => _setSelecting(!_selecting),
                      child: CapsuleLabel(
                        _selecting ? l10n.rulesSelectDone : l10n.rulesSelect,
                        size: CapsuleSize.header,
                        color: tone.ink,
                      ),
                    ),
                ],
              ),
            ),
            // 范围：全局规则对所有订阅生效，本订阅规则只对当前订阅生效
            if (canSwitch)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                // 鼠标操作的平台：两项的切换不用拉满整行，靠左、够宽就行
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: isDesktopPlatform ? 280 : double.infinity),
                child: SlideGrid(
                  key: const ValueKey('rule-scope'),
                  count: 2,
                  columns: 2,
                  itemHeight: pointerExtent(48),
                  selected: profileId == null ? 0 : 1,
                  labelOf: (i) => i == 0
                      ? l10n.appendRulesGlobalTitle
                      : l10n.appendRulesProfileTitle,
                  onSelect: (i) =>
                      onScopeChanged!(i == 0 ? null : currentProfileId),
                  itemBuilder: (context, i, selected) => FitLabel(
                    i == 0 ? l10n.appendRulesGlobalTitle : l10n.appendRulesProfileTitle,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ),
                  ),
                ),
              ),
            Expanded(
              // 换范围时，列表 200ms 淡入。加减规则不重建列表，滚动位置不动
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
                reverseDuration: Duration.zero,
                child: CustomScrollView(
                key: ValueKey('rules-$profileId'),
                slivers: [
                  // 已连接时改了规则：写一条不会自己消失的提示，点「重新连接」才重载内核
                  SliverToBoxAdapter(
                    child: ValueListenableBuilder<bool>(
                      valueListenable: cubit.pendingReconnect,
                      // 出现和消失都是原地展开 / 收起，下面的列表平着让位，不跳
                      builder: (context, pending, _) => Unfold(
                        open: pending,
                        child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                              child: Semantics(
                                liveRegion: true,
                                child: Row(
                                  key: const ValueKey('rules-pending'),
                                  children: [
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        l10n.rulesPendingReconnect,
                                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tone.ink),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    // 这一页唯一要人去点的动作：深蓝底
                                    Capsule(
                                      key: const ValueKey('rules-reconnect'),
                                      size: CapsuleSize.action,
                                      color: tone.sel,
                                      onTap: cubit.reconnect,
                                      child: CapsuleLabel(l10n.reconnect, size: CapsuleSize.action, color: tone.onSel),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                      ),
                    ),
                  ),
                  // 多选删除：选了几条、全选、删除。出现和消失也是原地展开 / 收起
                  SliverToBoxAdapter(
                    child: Unfold(
                      open: _selecting,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                        child: Row(
                          key: const ValueKey('rules-selection'),
                          children: [
                            const SizedBox(width: 6),
                            Expanded(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  l10n.rulesSelectedCount(picked.length),
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: tone.ink),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _pill(
                              key: const ValueKey('rules-select-all'),
                              allPicked ? l10n.deselectAll : l10n.selectAll,
                              () => setState(() {
                                if (allPicked) {
                                  _picked.clear();
                                } else {
                                  _picked.addAll([for (final e in entries) e.id]);
                                }
                              }),
                            ),
                            const SizedBox(width: 4),
                            _pill(
                              key: const ValueKey('rules-delete-selected'),
                              l10n.delete,
                              picked.isEmpty ? null : () => _confirmDeleteMany(context, picked),
                              ink: tone.bad,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  // 添加规则：一块，整块能点。在原地展开填写，不弹窗
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, Tiles.gap),
                      // 换范围时换一个新的（key 带着数据域）
                      child: ValueListenableBuilder<bool>(
                        valueListenable: cubit.pendingReconnect,
                        builder: (context, pending, _) => AddRuleInline(
                          key: ValueKey('add-rule-$profileId'),
                          profileId: profileId,
                          groups: rulesState.groups,
                          joinBottom: entries.isNotEmpty,
                          // 有改动等着「重新连接」：深蓝让给它
                          quiet: pending,
                          onOpenChanged: (open) => setState(() => _formOpen = open),
                          onAdded: (entry) {
                            cubit.afterAdd(entry);
                            // 未连接时自动生效；已连接时等用户点「重新连接」
                            cubit.applyAppendRules();
                          },
                        ),
                      ),
                    ),
                  ),
                  // 自己加的规则：每条一块，点一下原地展开改去向或删除
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    sliver: SliverList.separated(
                      itemCount: entries.length,
                      separatorBuilder: (context, index) => const SizedBox(height: Tiles.gap),
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        return UserRuleTile(
                          key: ValueKey('user-rule-${entry.id}'),
                          entry: entry,
                          groups: rulesState.groups,
                          // 表单收着：和上面那一块连成一组（它是第 0 块）。表单展开：这里另起一组。
                          // 圆角的变化由 Tile 自己渐变，和表单的展开、收起一起走
                          radius: _formOpen
                              ? tileRadius(index: index, count: entries.length)
                              : tileRadius(index: index + 1, count: entries.length + 1),
                          onTarget: (target) => cubit.setTarget(entry.id, target),
                          onDelete: () => _confirmDelete(context, entry.id),
                          picked: _selecting ? _picked.contains(entry.id) : null,
                          onPick: () => setState(() {
                            _picked.contains(entry.id) ? _picked.remove(entry.id) : _picked.add(entry.id);
                          }),
                        );
                      },
                    ),
                  ),
                  // 配置自带的规则：每条一块，值多的点一下原地展开看全部。不是订阅写的就写明是 App 的
                  if (originalRows.isNotEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
                        child: Semantics(
                          header: true,
                          child: Text(
                            rulesState.appDefault
                                ? l10n.appDefaultRules
                                : l10n.builtInRulesCount(originalRows.length),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: tone.mut,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (originalRows.isNotEmpty && rulesState.appDefault)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                        child: Text(
                          l10n.appDefaultRulesNote,
                          style: TextStyle(fontSize: 12, height: 1.45, color: tone.mut),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    sliver: SliverList.separated(
                      itemCount: originalRows.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: Tiles.gap),
                      itemBuilder: (context, index) => OriginalRuleTile(
                        row: originalRows[index],
                        radius: tileRadius(
                          index: index,
                          count: originalRows.length,
                        ),
                      ),
                    ),
                  ),
                  // 给悬浮的底部栏留出位置
                  SliverToBoxAdapter(
                    child: SizedBox(
                      key: const ValueKey('rules-bottom-clearance'),
                      height:
                          // 悬浮的底部栏只在手机主框架里有；桌面侧栏里的这一页没有
                          (inShell && MobileShellScope.has(context) ? kBarClearance : 16) +
                          MediaQuery.paddingOf(context).bottom,
                    ),
                  ),
                ],
              ),
              ),
            ),
          ],
        ),
      )),
    );
  }

  Future<void> _confirmDeleteMany(BuildContext context, Set<int> ids) async {
    final cubit = context.read<AppendRulesCubit>();
    final ok = await showConfirmSheet(
      context,
      title: S.of(context).confirmDelete,
      message: S.of(context).confirmDeleteRules(ids.length),
      confirmLabel: S.of(context).delete,
      destructive: true,
    );
    if (!ok) return;
    await cubit.deleteMany(ids);
    if (mounted) _setSelecting(false);
  }

  Future<void> _confirmDelete(BuildContext context, int id) async {
    // await 之前取好 Cubit，避免跨异步间隙用 context
    final cubit = context.read<AppendRulesCubit>();
    final ok = await showConfirmSheet(
      context,
      title: S.of(context).confirmDelete,
      message: S.of(context).confirmDeleteRule,
      confirmLabel: S.of(context).delete,
      destructive: true,
    );
    if (!ok) return;
    await cubit.deleteOne(id);
  }
}

/// 配置自带规则拆出来的行：按规则列表对象缓存。
final _rowsCache = Expando<List<OriginalRuleRow>>();
