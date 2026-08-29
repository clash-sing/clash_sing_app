import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/vm/proxies_page_vm.dart';
import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_symbols_icons/symbols.dart';

class ProxiesPageMobile extends ConsumerStatefulWidget {
  const ProxiesPageMobile({super.key});

  @override
  ConsumerState<ProxiesPageMobile> createState() => _ProxiesPageMobileState();
}

class _ProxiesPageMobileState extends ConsumerState<ProxiesPageMobile>
    with TickerProviderStateMixin {
  TabController? _tabController;

  @override
  void dispose() {
    _tabController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(proxiesPageViewModelProvider);
    _syncTabController(state.groups.length);
    final controller = _tabController;
    return SafeArea(
      child: Scaffold(
        appBar: AppBar(
          title: Text(S.of(context).proxyManagement),
          actions: [
            IconButton(
              icon: SettingsStorage().proxiesViewMode == 0
                  ? Icon(Symbols.grid_view)
                  : Icon(Symbols.list),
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
              icon: Icon(Symbols.speed),
              // 对当前 Tab 对应的分组测速
              onPressed: () {
                if (controller == null) return;
                final index = controller.index < state.groups.length ? controller.index : 0;
                ref
                    .read(proxiesPageViewModelProvider.notifier)
                    .testGroup(groupTag: state.groups[index].tag);
              },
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
            ? const SizedBox.shrink()
            : TabBarView(
                controller: controller,
                children: [for (final group in state.groups) _buildGroupPage(state, group)],
              ),
      ),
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
    final preservedIndex = _tabController == null
        ? 0
        : _tabController!.index.clamp(0, length - 1);
    _tabController?.dispose();
    _tabController = TabController(length: length, vsync: this, initialIndex: preservedIndex);
  }

  /// 构建单个分组页：选中信息栏 + 节点列表
  Widget _buildGroupPage(ProxiesPageState state, ClientGroup group) {
    return Column(
      children: [
        _buildSelectedInfoView(context, state, group),
        Expanded(child: _buildGroupItemsView(group)),
      ],
    );
  }

  /// 递归解析选中节点：若该节点本身是分组，则继续向下取分组中选中的节点
  ClientGroupItem? _resolveSelectedItem(ProxiesPageState state, String tag, Set<String> visited) {
    final nestedGroup = state.groups.firstWhereOrNull((g) => g.tag == tag);
    // 非分组 / 分组未选中 / 出现环（如 A→B→A）：返回 tag 对应的节点自身
    if (nestedGroup == null || nestedGroup.selected.isEmpty || !visited.add(tag)) {
      return state.groupItems.firstWhereOrNull((item) => item.tag == tag);
    }
    return _resolveSelectedItem(state, nestedGroup.selected, visited);
  }

  /// 当前选中节点的紧凑信息栏（类型 + 名称 + 延迟）
  Widget _buildSelectedInfoView(BuildContext context, ProxiesPageState state, ClientGroup group) {
    ClientGroupItem? selectedItem;
    if (group.selected.isNotEmpty) {
      selectedItem = _resolveSelectedItem(state, group.selected, {});
    }
    if (selectedItem == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 6.0),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
            decoration: BoxDecoration(
              color: Theme.of(context).splashColor,
              borderRadius: BorderRadius.circular(4.0),
            ),
            child: Text(
              selectedItem.type.toUpperCase(),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(selectedItem.tag, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
            decoration: BoxDecoration(
              color: Theme.of(context).splashColor,
              borderRadius: BorderRadius.circular(4.0),
            ),
            child: Text(
              selectedItem.urlTestTime == 0 ? ' -- ' : '${selectedItem.urlTestDelay}ms',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  /// 分组内节点列表，按视图模式显示网格或列表
  Widget _buildGroupItemsView(ClientGroup group) {
    if (SettingsStorage().proxiesViewMode == 0) {
      return GridView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 315,
          childAspectRatio: 4,
          crossAxisSpacing: 4,
          mainAxisSpacing: 4,
        ),
        itemCount: group.items?.length ?? 0,
        itemBuilder: (context, index) => _ProxyItem(
          context: context,
          ref: ref,
          group: group,
          item: group.items![index],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      itemCount: group.items?.length ?? 0,
      itemBuilder: (context, index) => _ProxyItem(
        context: context,
        ref: ref,
        group: group,
        item: group.items![index],
        padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 12.0),
      ),
      separatorBuilder: (context, index) => const SizedBox(height: 4),
    );
  }
}

class _ProxyItem extends StatelessWidget {
  const _ProxyItem({
    required this.context,
    required this.ref,
    required this.group,
    required this.item,
    EdgeInsets? padding,
  }) : padding = padding ?? const EdgeInsets.symmetric(horizontal: 8.0);

  final BuildContext context;
  final WidgetRef ref;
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
            ? () => ref
                  .read(proxiesPageViewModelProvider.notifier)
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
                child: Text(
                  item.urlTestTime == 0 ? ' -- ' : '${item.urlTestDelay}ms',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
