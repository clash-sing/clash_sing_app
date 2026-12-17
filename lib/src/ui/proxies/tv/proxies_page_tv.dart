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
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus_scope.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/proxies_sort.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// TV 代理页：左侧组列表 + 右侧节点网格。从主屏的节点行打开，按返回键回主屏。
///
/// 与手机版（TabBar 横滑切组）不同，分组切换是纯 UI 态（[_selectedGroup]），
/// 不调内核 setGroupExpand。打开时右边先显示正在用的节点所在的组（选中链路的最后一组），
/// 焦点落在正在用的节点上：换节点就是方向键挪过去、按确认。页头只有对当前组的测速；
/// 排序方式不常改，放在设置的高级设置里。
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

  @override
  void dispose() {
    for (final controller in _gridControllers.values) {
      controller.dispose();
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
    // 正在用的节点所在的组：默认组一路选下去的最后一组（没连接时为空）
    final liveGroup = context.select<GroupCubit, String?>((cubit) => cubit.state.groups.lastOrNull?.tag);
    final connected = context.select<VpnBloc, bool>((bloc) => bloc.state.proxyState is ProxyStarted);
    if (state.groups.isEmpty) {
      final hasProfile = context.select<ProfileCubit, bool>((cubit) => cubit.state.profileId > 0);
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
            onActivate: () {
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
            child: ListView.builder(
              // 左边和页头标题对齐；四周留出焦点框伸出去的地方
              padding: const EdgeInsets.fromLTRB(TvStyle.pageX - 8, 0, TvStyle.gap, TvStyle.pageBottom),
              itemCount: state.groups.length,
              itemBuilder: (context, index) {
                final entry = _buildGroupEntry(context, state, index, groupIndex);
                // 这一组里没有选中的节点（没连接时）：默认焦点落在左边这一组上
                final nodeMarked = group.items?.any((item) => item.tag == group.selected) ?? false;
                return index == groupIndex && !nodeMarked ? TvDefaultFocus(child: entry) : entry;
              },
            ),
          ),
          Expanded(child: _buildNodeGrid(context, group, connected: connected)),
        ],
      ),
    );
  }

  /// 左侧组列表条目：OK/点击把右侧网格切到该组，当前组是深蓝底
  Widget _buildGroupEntry(BuildContext context, ProxiesState state, int index, int current) {
    return TvListItem(
      key: ValueKey('tv-group-item-$index'),
      title: Text(state.groups[index].tag, maxLines: 1, overflow: TextOverflow.ellipsis),
      // 当前组：深蓝胶囊（和手机的分组标签一样），不另加对勾
      selected: current == index,
      onActivate: () => setState(() => _selectedGroup = index),
    );
  }

  /// 右侧节点网格：按排序设置排列；不可选组（如 urltest）的节点不可聚焦。
  /// 选中的节点标成默认焦点；它在下面看不见的地方时，第一次显示就先滚到它那一行。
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
    const padding = EdgeInsets.fromLTRB(TvStyle.focusReach, 0, TvStyle.pageX - 8, TvStyle.pageBottom);
    const maxCrossAxisExtent = 300.0;
    const crossAxisSpacing = 2 * TvStyle.focusReach;
    // 加上一格上下自带的留白（见 TvStyle.gap）；左右的缝和上下的一样宽
    final mainAxisExtent = 28 + 40 * textScale + 2 * TvStyle.focusReach;
    final selectedIndex = sortedItems.indexWhere((item) => item.tag == group.selected);
    final grid = LayoutBuilder(
      builder: (context, constraints) {
        // 和 SliverGridDelegateWithMaxCrossAxisExtent 同一个算法：一行放几格
        final columns = ((constraints.maxWidth - padding.horizontal) / (maxCrossAxisExtent + crossAxisSpacing)).ceil();
        final row = selectedIndex < 0 ? 0 : selectedIndex ~/ math.max(1, columns);
        return GridView.builder(
          // 每个分组一个网格、一个滚动位置：切到别的组不带着上一组的位置
          key: ValueKey('tv-proxy-grid-${group.tag}'),
          // 选中的节点在下面时，先滚到它的上一行，让它带着上下文出现在屏幕里
          controller: _gridController(group.tag, math.max(0, row - 1) * mainAxisExtent),
          padding: padding,
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: maxCrossAxisExtent,
            mainAxisExtent: mainAxisExtent,
            crossAxisSpacing: crossAxisSpacing,
            mainAxisSpacing: 0,
          ),
          itemCount: sortedItems.length,
          itemBuilder: (context, index) => _buildNodeCard(context, group, sortedItems[index]),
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
          padding: const EdgeInsets.fromLTRB(TvStyle.focusReach + 4, 0, TvStyle.pageX, 4),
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

  ScrollController _gridController(String tag, double initialOffset) =>
      _gridControllers.putIfAbsent(tag, () => ScrollController(initialScrollOffset: initialOffset));

  /// 一张节点卡片：名字加延迟；正在用的节点是深蓝底，并标成默认焦点
  Widget _buildNodeCard(BuildContext context, ClientGroup group, ClientGroupItem item) {
    final tone = AppTone.of(context);
    final selected = group.selected == item.tag;
    // 测过但没有结果（逐个测速时测不通，或整组测速过了超时还没有结果）写「超时」
    final timedOut = latencyVerdicts.timedOut(group.tag, urlTestTime: item.urlTestTime, node: item.tag);
    final card = TvCard(
      key: ValueKey('tv-proxy-card-${item.tag}'),
      selected: selected,
      padding: const EdgeInsets.fromLTRB(18, 10, 16, 10),
      onActivate: group.selectable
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
            onSel: selected,
          ),
        ],
      ),
    );
    return selected ? TvDefaultFocus(child: card) : card;
  }
}
