import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/proxies_sort.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:collection/collection.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// TV 代理页：左侧组列表 + 右侧节点网格。从主屏的节点行打开，按返回键回主屏。
///
/// 与手机版（TabBar 横滑切组）不同，分组切换是纯 UI 态（[_selectedGroup]），
/// 不调内核 setGroupExpand。左边的组拿到焦点就切过去，不用按确认键。
/// 打开时右边先显示选中链路里最后一个能手动选的组（正在用的节点在自动选节点的组里时，
/// 显示把它选进来的那一组），焦点落在那一组选中的节点上：换节点就是方向键挪过去、按确认。
/// 页头只有对当前组的测速；排序方式不常改，放在设置的进阶配置里。
///
/// 没连接时节点和测速都按不了（内核没在跑），不带底色、拿不到焦点，焦点落在左边的组上。
///
/// 左边的组和右边的节点各拼成一组拼块（节点按列拼，和手机的节点网格一样）。
///
/// 样子和手机一样：当前组、选中的节点是深蓝底；延迟的数字按快慢上色（和手机同一组分档）。
class ProxiesPageTv extends StatefulWidget {
  const ProxiesPageTv({super.key});

  @override
  State<ProxiesPageTv> createState() => _ProxiesPageTvState();
}

class _ProxiesPageTvState extends State<ProxiesPageTv> {
  /// 当前选中组索引（纯 UI 态，不调内核 setGroupExpand）；null 表示还没定，
  /// 第一次有分组数据时取正在用的节点所在的组
  int? _selectedGroup;

  final ProxiesOrder _order = ProxiesOrder();

  @override
  void initState() {
    super.initState();
    latencyVerdicts.tick.addListener(_onLatencyVerdict);
  }

  /// 左边每一组的焦点：从节点网格往左回来时直接交给正在显示的那一组
  final Map<int, FocusNode> _groupNodes = {};

  /// 上一次重建时的订阅和正在用的组
  (int, String?)? _seenFor;

  /// 节点页不在前台时换了订阅，或者正在用的组变了（例如在主屏连上了）：忘掉上次看的是哪一组、
  /// 各组滚到了哪里，也让焦点管理忘掉上次离开时的那一项。再打开时和第一次打开一样，显示正在用的
  /// 节点所在的组，滚到它那一行，焦点落在它上面。节点页在前台时不动，免得正看着的组突然被换掉。
  void _forgetSelectionIfChanged(int profileId, String? liveGroup) {
    final seen = (profileId, liveGroup);
    if (seen == _seenFor) return;
    final first = _seenFor == null;
    _seenFor = seen;
    // 只读当时的值、不登记依赖：登记了以后每次进出节点页都要整页重建
    if (first || TickerMode.getValuesNotifier(context).value.enabled) return;
    _selectedGroup = null;
    // 等这一帧画完再让焦点管理忘掉：这一帧里刚拆掉的部件那时已经清理完，不会去查它们的祖先
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) TvFocusScope.forgetFocusIn(context);
    });
    // 新订阅里常有同名的组，按组名留着的滚动位置要作废：换新的控制器，网格也整个重建
    // （同一个网格换控制器时会接着用原来的滚动位置）。等这一帧网格换上新的以后再释放旧的
    final old = _gridControllers.values.toList();
    _gridControllers.clear();
    _gridGeneration++;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final controller in old) {
        controller.dispose();
      }
    });
  }

  FocusNode _groupNode(int index) => _groupNodes.putIfAbsent(index, () => FocusNode(debugLabel: 'tv-group-$index'));

  /// 节点网格（量它的左边界用）
  final GlobalKey _gridBox = GlobalKey();

  /// 在最左一列的节点上按左键：回到正在显示的那一组。按几何找最近的会落到旁边的组上，
  /// 而左边的组一拿到焦点就切过去，右边的节点就整个换掉了。
  KeyEventResult _onGridKey(FocusNode node, KeyEvent event, int current) {
    if (event.logicalKey != LogicalKeyboardKey.arrowLeft) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return KeyEventResult.ignored;
    final focused = FocusManager.instance.primaryFocus;
    final box = _gridBox.currentContext?.findRenderObject();
    if (focused == null || focused.context == null || box is! RenderBox || !box.attached) {
      return KeyEventResult.ignored;
    }
    final gridLeft = box.localToGlobal(Offset.zero).dx;
    if (focused.rect.left - gridLeft > Tiles.gap + 1) return KeyEventResult.ignored;
    _groupNode(current).requestFocus();
    return KeyEventResult.handled;
  }

  @override
  void dispose() {
    for (final controller in _gridControllers.values) {
      controller.dispose();
    }
    for (final node in _groupNodes.values) {
      node.dispose();
    }
    latencyVerdicts.tick.removeListener(_onLatencyVerdict);
    super.dispose();
  }

  /// 逐个测速结束：重画一次，列表重新排序。
  void _onLatencyVerdict() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ProxiesCubit>().state;
    final l10n = S.of(context);
    // 打开时显示的组：默认组一路选下去的链路里，最后一个能手动选的组（没连接时为空）。
    // 链路最后一组是自动选节点的组时，换节点要在把它选进来的那一组里换
    final liveGroup = context.select<GroupCubit, String?>((cubit) {
      final chain = cubit.state.groups;
      return (chain.lastWhereOrNull((g) => g.selectable) ?? chain.lastOrNull)?.tag;
    });
    final connected = context.select<VpnBloc, bool>((bloc) => bloc.state.proxyState is ProxyStarted);
    final profileId = context.select<ProfileCubit, int>((cubit) => cubit.state.profileId);
    _forgetSelectionIfChanged(profileId, liveGroup);
    if (state.groups.isEmpty) {
      final hasProfile = profileId > 0;
      return Scaffold(
        backgroundColor: const Color(0x00000000),
        appBar: tvAppBar(context, title: l10n.proxyManagement),
        body: Center(
          child: Text(
            // 有订阅时分组还在加载，留空，不写「暂无订阅」
            hasProfile ? '' : l10n.nodesNeedSubscription,
            style: TextStyle(fontSize: TvStyle.title, color: AppTone.of(context).mut),
          ),
        ),
      );
    }
    _selectedGroup ??= math.max(
      0,
      state.groups.indexWhere((g) => g.tag == (liveGroup ?? state.singBox?.defaultGroup)),
    );
    // 订阅切换等场景下 _selectedGroup 可能越界，钳制到最后一个组
    final groupIndex = math.min(_selectedGroup!, state.groups.length - 1);
    final group = state.groups[groupIndex];
    return Scaffold(
      backgroundColor: const Color(0x00000000),
      appBar: tvAppBar(
        context,
        title: l10n.proxyManagement,
        actions: [
          // 测速：对右侧当前展示的分组发起 url test
          TvChip(
            key: const ValueKey('tv-proxies-test'),
            icon: const SweepIcon(icon: CsIcons.speed),
            label: l10n.speedTestShort,
            // 没连接时测不了（测速走内核）
            onActivate: !connected
                ? null
                : () {
                    context.read<ProxiesCubit>().testGroup(groupTag: group.tag);
                    // 延迟数字先变淡、测速图标摆一下：看得见按下去了
                    markLatencyTesting();
                  },
          ),
        ],
      ),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 248,
            child: ListView(
              // 左边和页头标题对齐
              padding: const EdgeInsets.fromLTRB(TvStyle.pageX, 0, TvStyle.gap, TvStyle.pageBottom),
              children: [
                TvTileColumn(tiles: [
                  for (var index = 0; index < state.groups.length; index++)
                    (r) {
                      final entry = _buildGroupEntry(context, state, index, groupIndex, r);
                      // 右边没有能拿焦点的选中节点（没连接、或这一组自动选节点）：默认焦点落在左边这一组上
                      final nodeMarked = connected &&
                          group.selectable &&
                          (group.items?.any((item) => item.tag == group.selected) ?? false);
                      return TvDefaultFocus(enabled: index == groupIndex && !nodeMarked, child: entry);
                    },
                ]),
              ],
            ),
          ),
          Expanded(
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (node, event) => _onGridKey(node, event, groupIndex),
              child: KeyedSubtree(key: _gridBox, child: _buildNodeGrid(context, group, connected: connected)),
            ),
          ),
        ],
      ),
    );
  }

  /// 左侧组列表条目：拿到焦点（或按确认、点击）就把右侧网格切到该组，当前组是深蓝底
  Widget _buildGroupEntry(BuildContext context, ProxiesState state, int index, int current, BorderRadius radius) {
    void show() {
      if (_selectedGroup != index) setState(() => _selectedGroup = index);
    }

    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (focused) {
        if (focused) show();
      },
      child: TvListItem(
        key: ValueKey('tv-group-item-$index'),
        focusNode: _groupNode(index),
        radius: radius,
        title: Text(state.groups[index].tag, maxLines: 1, overflow: TextOverflow.ellipsis),
        // 当前组：深蓝底（和手机的分组标签一样），不另加对勾
        selected: current == index,
        onActivate: show,
      ),
    );
  }

  /// 右侧节点网格：按排序设置排列，按列拼成一组拼块；不可选组（如 urltest）的节点、
  /// 没连接时的节点不可聚焦。选中的节点标成默认焦点；它在下面看不见的地方时，
  /// 第一次显示就先滚到它那一行。
  Widget _buildNodeGrid(BuildContext context, ClientGroup group, {required bool connected}) {
    final tone = AppTone.of(context);
    // 排序副本：不修改 state 原始列表（同手机版）
    // 逐个测速进行中保持原来的顺序
    final sortedItems = _order.sort(
      group.tag,
      group.items,
      SettingsStorage().proxiesSortMode,
      hold: latencyVerdicts.testing,
    );
    // 一格的高度跟着系统字号走：节点名两行（主行加副行）放大以后也不被裁掉
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    const padding = EdgeInsets.fromLTRB(0, 0, TvStyle.pageX, TvStyle.pageBottom);
    // 一格最宽多少跟着系统字号走：字放大了一格也放宽（少放一列），节点名不被挤得只剩半截
    final maxCrossAxisExtent = 300.0 * textScale.clamp(1.0, 2.0);
    final mainAxisExtent = 28 + 40 * textScale;
    final selectedIndex = sortedItems.indexWhere((item) => item.tag == group.selected);
    final grid = LayoutBuilder(
      builder: (context, constraints) {
        // 一行放几格：每格不宽于 maxCrossAxisExtent（和 SliverGridDelegateWithMaxCrossAxisExtent 同一个算法）。
        // 列数要先算出来，每一块的圆角按它在第几行第几列定
        final columns = math.max(1, ((constraints.maxWidth - padding.horizontal) / (maxCrossAxisExtent + Tiles.gap)).ceil());
        final row = selectedIndex < 0 ? 0 : selectedIndex ~/ columns;
        return GridView.builder(
          // 每个分组一个网格、一个滚动位置：切到别的组不带着上一组的位置
          key: ValueKey('tv-proxy-grid-${group.tag}-$_gridGeneration'),
          // 选中的节点在下面时，先滚到它的上一行，让它带着上下文出现在屏幕里
          controller: _gridController(group.tag, math.max(0, row - 1) * (mainAxisExtent + Tiles.gap)),
          padding: padding,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: mainAxisExtent,
            crossAxisSpacing: Tiles.gap,
            mainAxisSpacing: Tiles.gap,
          ),
          itemCount: sortedItems.length,
          itemBuilder: (context, index) => _buildNodeCard(
            context,
            group,
            sortedItems[index],
            radius: tileRadius(index: index, count: sortedItems.length, columns: columns),
            connected: connected,
          ),
        );
      },
    );
    final note = !connected
        ? S.of(context).nodesNotConnectedNote
        : group.selectable
        ? null
        // 自动选节点的组：节点只能看、不能选，上面写一句为什么按不动
        : S.of(context).autoGroupHint;
    if (note == null) return grid;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, TvStyle.pageX, 10),
          child: Text(
            note,
            style: TextStyle(fontSize: TvStyle.label, color: tone.mut),
          ),
        ),
        Expanded(child: grid),
      ],
    );
  }

  /// 每个分组的网格滚动控制器：第一次显示这一组时从 [initialOffset] 开始
  final Map<String, ScrollController> _gridControllers = {};

  /// 网格作废过几次（见 [_forgetSelectionIfChanged]）：变了以后各组的网格整个重建
  int _gridGeneration = 0;

  ScrollController _gridController(String tag, double initialOffset) =>
      _gridControllers.putIfAbsent(tag, () => ScrollController(initialScrollOffset: initialOffset));

  /// 一张节点卡片：名字加延迟；正在用的节点是深蓝底，并标成默认焦点。
  /// 按不了的（没连接，或这一组自动选节点）不带底色、拿不到焦点，只能看。
  Widget _buildNodeCard(
    BuildContext context,
    ClientGroup group,
    ClientGroupItem item, {
    required BorderRadius radius,
    required bool connected,
  }) {
    final tone = AppTone.of(context);
    final selected = group.selected == item.tag;
    final pickable = connected && group.selectable;
    // 测过但没有结果（逐个测速时测不通，或整组测速过了超时还没有结果）写「超时」
    final timedOut = latencyVerdicts.timedOut(group.tag, urlTestTime: item.urlTestTime, node: item.tag);
    final card = TvCard(
      key: ValueKey('tv-proxy-card-${item.tag}'),
      selected: selected,
      radius: radius,
      color: pickable ? null : const Color(0x00000000),
      padding: const EdgeInsets.fromLTRB(18, 10, 16, 10),
      onActivate: pickable
          ? () => context
                .read<ProxiesCubit>()
                .selectProxy(groupTag: group.tag, outboundTag: item.tag)
          : null,
      child: Row(
        children: [
          Expanded(
            child: NodeLabel(
              name: item.tag,
              fontSize: TvStyle.body,
              color: selected ? tone.onSel : tone.ink,
              mutedColor: selected ? tone.onSel.withValues(alpha: 0.78) : tone.mut,
            ),
          ),
          const SizedBox(width: 10),
          LatencyText(
            delay: timedOut ? 0 : item.urlTestDelay,
            tested: timedOut || item.urlTestTime != 0,
            size: TvStyle.title,
            unitSize: 12,
            timeoutSize: TvStyle.label,
            // 一屏很多个延迟数字：测速时改颜色变淡，不给每个数字套一层透明度
            dimWithColor: true,
            onSel: selected,
          ),
        ],
      ),
    );
    return TvDefaultFocus(enabled: selected && pickable, child: card);
  }
}
