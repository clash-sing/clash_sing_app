import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_style.dart';
import 'package:clash_sing_app/src/utils/proxies_sort.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// TV 代理页：左侧组列表（焦点驱动选中）+ 右侧节点网格。
///
/// 与手机版（TabBar 横滑切组）不同，分组切换是纯 UI 态（[_selectedGroup]），
/// 不调内核 setGroupExpand；AppBar 提供对当前组的测速与排序（自绘弹窗）。
class ProxiesPageTv extends StatefulWidget {
  const ProxiesPageTv({super.key});

  @override
  State<ProxiesPageTv> createState() => _ProxiesPageTvState();
}

class _ProxiesPageTvState extends State<ProxiesPageTv> {
  /// 当前选中组索引（纯 UI 态，不调内核 setGroupExpand）
  int _selectedGroup = 0;

  final ProxiesOrder _order = ProxiesOrder();

  @override
  void initState() {
    super.initState();
    latencyVerdicts.tick.addListener(_onLatencyVerdict);
  }

  @override
  void dispose() {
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
    if (state.groups.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(S.of(context).proxyManagement)),
        body: Center(child: Text(S.of(context).noSubscriptions)),
      );
    }
    // 订阅切换等场景下 _selectedGroup 可能越界，钳制到最后一个组
    final group = state.groups[math.min(_selectedGroup, state.groups.length - 1)];
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).proxyManagement),
        actions: [
          // 测速：对右侧当前展示的分组发起 url test
          IconButton(
            iconSize: 28,
            padding: const EdgeInsets.all(12),
            icon: const Icon(Icons.speed),
            onPressed: () => context
                .read<ProxiesCubit>()
                .testGroup(groupTag: group.tag),
          ),
          IconButton(
            iconSize: 28,
            padding: const EdgeInsets.all(12),
            icon: const Icon(Icons.sort),
            onPressed: () => _showSortDialog(context),
          ),
        ],
      ),
      body: Row(
        children: [
          SizedBox(
            width: 320,
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: state.groups.length,
              itemBuilder: (context, index) => _buildGroupEntry(context, state, index),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: _buildNodeGrid(context, group)),
        ],
      ),
    );
  }

  /// 左侧组列表条目：OK/点击把右侧网格切到该组，当前组行尾显示选中标记
  Widget _buildGroupEntry(BuildContext context, ProxiesState state, int index) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TvListItem(
        key: ValueKey('tv-group-item-$index'),
        title: Text(state.groups[index].tag),
        trailing: _selectedGroup == index ? const Icon(Icons.check_circle) : null,
        onActivate: () => setState(() => _selectedGroup = index),
      ),
    );
  }

  /// 右侧节点网格：按排序设置排列；不可选组（如 urltest）的节点不可聚焦
  Widget _buildNodeGrid(BuildContext context, ClientGroup group) {
    final scheme = Theme.of(context).colorScheme;
    // 排序副本：不修改 state 原始列表（同手机版）
    // 逐个测速进行中保持原来的顺序
    final sortedItems = _order.sort(
      group.tag,
      group.items,
      SettingsStorage().proxiesSortMode,
      hold: latencyVerdicts.testing,
    );
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 320,
        childAspectRatio: 3.2,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: sortedItems.length,
      itemBuilder: (context, index) {
        final item = sortedItems[index];
        final selected = group.selected == item.tag;
        return TvCard(
          key: ValueKey('tv-proxy-card-${item.tag}'),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          onActivate: group.selectable
              ? () => context
                    .read<ProxiesCubit>()
                    .selectProxy(groupTag: group.tag, outboundTag: item.tag)
              : null,
          child: DecoratedBox(
            // 选中节点叠加 primaryContainer 底色（TvCard 自身底色不感知选中态）
            decoration: BoxDecoration(
              color: selected ? scheme.primaryContainer : null,
              borderRadius: BorderRadius.circular(TvStyle.borderRadius),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    item.tag,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                _DelayBadge(item: item),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 排序选择弹窗：自绘三项 TvListItem，当前模式行尾打勾，激活即持久化并关闭
  Future<void> _showSortDialog(BuildContext context) async {
    final currentMode = SettingsStorage().proxiesSortMode;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(S.of(dialogContext).sortBy),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final mode in ProxiesSortMode.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TvListItem(
                  key: ValueKey('tv-sort-item-${mode.mode}'),
                  title: Text(_sortLabel(dialogContext, mode)),
                  trailing: currentMode == mode ? const Icon(Icons.done) : null,
                  onActivate: () {
                    SettingsStorage().proxiesSortMode = mode;
                    Navigator.of(dialogContext).pop();
                  },
                ),
              ),
          ],
        ),
      ),
    );
    // 排序设置存于 SettingsStorage（非响应式），关闭弹窗后手动刷新网格排序
    if (mounted) setState(() {});
  }
}

/// 延迟徽章：未测速显示 '--'，已测速显示 `<delay>ms`（与手机版一致）
class _DelayBadge extends StatelessWidget {
  const _DelayBadge({required this.item});

  final ClientGroupItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context).splashColor.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        item.urlTestTime == 0 ? '--' : '${item.urlTestDelay}ms',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }
}

/// 排序项文案（与手机版 _sortLabel 相同的 S key）
String _sortLabel(BuildContext context, ProxiesSortMode mode) => switch (mode) {
      ProxiesSortMode.def => S.of(context).sortDefault,
      ProxiesSortMode.name => S.of(context).sortByName,
      ProxiesSortMode.delay => S.of(context).sortByDelay,
    };
