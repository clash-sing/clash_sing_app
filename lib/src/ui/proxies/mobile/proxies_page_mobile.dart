import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:clash_sing_app/src/ui/widgets/empty_state.dart';
import 'package:clash_sing_app/src/ui/widgets/latency_label.dart';
import 'package:clash_sing_app/src/utils/proxies_sort.dart';
import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:go_router/go_router.dart';

class ProxiesPageMobile extends StatefulWidget {
  const ProxiesPageMobile({super.key});

  @override
  State<ProxiesPageMobile> createState() => _ProxiesPageMobileState();
}

class _ProxiesPageMobileState extends State<ProxiesPageMobile>
    with TickerProviderStateMixin {
  TabController? _tabController;

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ProxiesCubit>().state;
    _syncTabController(state.groups.length);
    final controller = _tabController;
    return SafeArea(
      // 顶部交给 AppBar 自己避让状态栏：否则状态栏那一条露出页面底色，和 AppBar 颜色不一致
      top: false,
      child: Scaffold(
        appBar: AppBar(
          title: Text(S.of(context).proxyManagement),
          actions: [
            IconButton(
              icon: SettingsStorage().proxiesViewMode == 0
                  ? Icon(Icons.grid_view)
                  : Icon(Icons.list),
              tooltip: SettingsStorage().proxiesViewMode == 0
                  ? S.of(context).switchToListView
                  : S.of(context).switchToGridView,
              onPressed: () {
                if (SettingsStorage().proxiesViewMode == 0) {
                  SettingsStorage().proxiesViewMode = 1;
                } else {
                  SettingsStorage().proxiesViewMode = 0;
                }
                setState(() {}); // 更新 UI
              },
            ),
            IconButton(
              icon: Icon(Icons.speed),
              tooltip: S.of(context).testGroupLatency,
              // 对当前 Tab 对应的分组测速
              onPressed: () {
                if (controller == null) return;
                final index = controller.index < state.groups.length ? controller.index : 0;
                context
                    .read<ProxiesCubit>()
                    .testGroup(groupTag: state.groups[index].tag);
              },
            ),
            PopupMenuButton<ProxiesSortMode>(
              icon: Icon(Icons.sort),
              tooltip: S.of(context).sortBy,
              initialValue: SettingsStorage().proxiesSortMode,
              onSelected: (mode) {
                SettingsStorage().proxiesSortMode = mode;
                setState(() {}); // 更新列表排序
              },
              itemBuilder: (context) => buildProxiesSortMenuItems(
                context: context,
                currentMode: SettingsStorage().proxiesSortMode,
              ),
            ),
          ],
          bottom: controller == null
              ? null
              : TabBar(
                  controller: controller,
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [for (final group in state.groups) Tab(text: group.tag)],
                ),
        ),
        body: controller == null
            ? _buildEmptyView(context)
            : TabBarView(
                controller: controller,
                children: [for (final group in state.groups) _buildGroupPage(state, group)],
              ),
      ),
    );
  }

  /// 没有任何分组时的占位：还没有订阅就引导去添加，否则只说明没有节点
  Widget _buildEmptyView(BuildContext context) {
    final hasProfile = context.select<ProfileCubit, bool>(
      (cubit) => cubit.state.profileId > 0,
    );
    return EmptyState(
      icon: Icons.dns_outlined,
      title: S.of(context).noProxies,
      tip: S.of(context).noProxiesTip,
      actionLabel: hasProfile ? null : S.of(context).addSubscription,
      onAction: hasProfile ? null : () => context.push(AppRouter.editSub),
    );
  }

  /// 分组数量随订阅动态变化，DefaultTabController 无法处理 length 变化，手动同步
  void _syncTabController(int length) {
    if (length <= 0) {
      _tabController?.dispose();
      _tabController = null;
      return;
    }
    if (_tabController?.length == length) return;
    // 重建时尽量保留当前停留在的 Tab
    final preservedIndex = _tabController == null ? 0 : _tabController!.index.clamp(0, length - 1);
    _tabController?.dispose();
    _tabController = TabController(length: length, vsync: this, initialIndex: preservedIndex);
  }

  /// 构建单个分组页：选中信息栏 + 节点列表
  Widget _buildGroupPage(ProxiesState state, ClientGroup group) {
    return Column(
      children: [
        _buildSelectedInfoView(context, state, group),
        Expanded(child: _buildGroupItemsView(group)),
      ],
    );
  }

  /// 递归解析选中链：若该节点本身是分组，则继续向下取分组中选中的节点。
  /// 返回 (tag 链, 最终节点)，链末位为实际节点的 tag，前面是途经的嵌套分组 tag
  (List<String>, ClientGroupItem?) _resolveSelectedItem(
    ProxiesState state,
    String tag,
    Set<String> visited,
  ) {
    final nestedGroup = state.groups.firstWhereOrNull((g) => g.tag == tag);
    // 非分组 / 分组未选中 / 出现环（如 A→B→A）：到达链末端
    if (nestedGroup == null || nestedGroup.selected.isEmpty || !visited.add(tag)) {
      final item = state.groupItems.firstWhereOrNull((item) => item.tag == tag);
      return ([tag], item);
    }
    final (subTags, subItem) = _resolveSelectedItem(state, nestedGroup.selected, visited);
    return ([tag, ...subTags], subItem);
  }

  /// 当前选中节点的紧凑信息栏（类型 + 链路 + 延迟）
  Widget _buildSelectedInfoView(BuildContext context, ProxiesState state, ClientGroup group) {
    final (tags, selectedItem) = group.selected.isNotEmpty
        ? _resolveSelectedItem(state, group.selected, {})
        : (const <String>[], null);
    if (selectedItem == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Flexible(
            // 嵌套分组场景显示链路：途经分组 tag / 最终节点 tag
            child: Text(tags.join(' / '), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
            decoration: BoxDecoration(
              color: Theme.of(context).splashColor,
              borderRadius: BorderRadius.circular(4.0),
            ),
            child: LatencyLabel(
              urlTestTime: selectedItem.urlTestTime,
              urlTestDelay: selectedItem.urlTestDelay,
            ),
          ),
        ],
      ),
    );
  }

  /// 分组内节点列表，按排序规则和视图模式显示网格或列表
  Widget _buildGroupItemsView(ClientGroup group) {
    // 排序副本：不修改 state 原始列表，"默认"排序才能还原订阅配置顺序
    final sortedItems = sortGroupItems(group.items, SettingsStorage().proxiesSortMode);
    if (SettingsStorage().proxiesViewMode == 0) {
      return GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 315,
          childAspectRatio: 4,
          crossAxisSpacing: 4,
          mainAxisSpacing: 4,
        ),
        itemCount: sortedItems.length,
        itemBuilder: (context, index) =>
            _ProxyItem(context: context, group: group, item: sortedItems[index]),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      itemCount: sortedItems.length,
      itemBuilder: (context, index) => _ProxyItem(
        context: context,
        group: group,
        item: sortedItems[index],
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 12.0),
      ),
      separatorBuilder: (context, index) => const SizedBox(height: 4),
    );
  }
}

/// 排序菜单项的标签文案
String _sortLabel(BuildContext context, ProxiesSortMode mode) => switch (mode) {
  ProxiesSortMode.def => S.of(context).sortDefault,
  ProxiesSortMode.name => S.of(context).sortByName,
  ProxiesSortMode.delay => S.of(context).sortByDelay,
};

/// 排序菜单项行尾的提示图标
IconData _sortHintIcon(ProxiesSortMode mode) => switch (mode) {
  ProxiesSortMode.def => Icons.reorder,
  ProxiesSortMode.name => Icons.sort_by_alpha,
  ProxiesSortMode.delay => Icons.speed,
};

/// 构建排序菜单项列表：内容水平居中，[currentMode] 对应项行首显示勾选图标。
///
/// 不使用 [CheckedPopupMenuItem]：它的勾选图标放在 ListTile.leading 槽位，
/// 未选中时仅透明不移除，常驻的 24x24 占位会把 child 挤向右侧导致无法居中。
/// 这里改用 [PopupMenuItem] 自行排布：Center 在菜单项的宽松约束下撑满整行实现居中，
/// 行首勾选图标配等宽占位（18px），保证三项文字列对齐。
List<PopupMenuEntry<ProxiesSortMode>> buildProxiesSortMenuItems({
  required BuildContext context,
  required ProxiesSortMode currentMode,
}) {
  return [
    for (final mode in ProxiesSortMode.values)
      PopupMenuItem<ProxiesSortMode>(
        key: ValueKey('sort-item-${mode.mode}'),
        padding: EdgeInsets.zero,
        value: mode,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (mode == currentMode) const Icon(Icons.done, size: 18) else const SizedBox(width: 18),
              const SizedBox(width: 8),
              Text(_sortLabel(context, mode)),
              const SizedBox(width: 8),
              Icon(_sortHintIcon(mode), size: 16, color: Theme.of(context).hintColor),
            ],
          ),
        ),
      ),
  ];
}

class _ProxyItem extends StatelessWidget {
  const _ProxyItem({
    required this.context,
    required this.group,
    required this.item,
    EdgeInsets? padding,
  }) : padding = padding ?? const EdgeInsets.symmetric(horizontal: 8.0);

  final BuildContext context;
  final ClientGroup group;
  final ClientGroupItem item;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: group.selected == item.tag
          ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 1)
          : Theme.of(context).colorScheme.surfaceBright,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: group.selectable
            ? () => context
                  .read<ProxiesCubit>()
                  .selectProxy(groupTag: group.tag, outboundTag: item.tag)
            : null,
        child: Container(
          padding: padding,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  item.tag,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
                decoration: BoxDecoration(
                  color: Theme.of(context).splashColor.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4.0),
                ),
                child: LatencyLabel(
                  urlTestTime: item.urlTestTime,
                  urlTestDelay: item.urlTestDelay,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
