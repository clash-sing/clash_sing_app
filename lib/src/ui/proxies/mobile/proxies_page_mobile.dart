import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/vm/proxies_page_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/normal_button.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_symbols_icons/symbols.dart';

class ProxiesPageMobile extends ConsumerStatefulWidget {
  const ProxiesPageMobile({super.key});

  @override
  ConsumerState<ProxiesPageMobile> createState() => _ProxiesPageMobileState();
}

class _ProxiesPageMobileState extends ConsumerState<ProxiesPageMobile> {
  late ProxiesPageState _proxiesPageState;
  final ScrollController _scrollController = ScrollController();
  final Map<String, GlobalKey> _groupKeys = {};
  final Map<String, ExpansibleController> _expansionControllers = {};

  @override
  Widget build(BuildContext context) {
    _proxiesPageState = ref.watch(proxiesPageViewModelProvider);
    // 预先为所有组创建 GlobalKey，避免未构建的组无 key 可用
    for (final group in _proxiesPageState.groups) {
      _groupKeys.putIfAbsent(group.tag, () => GlobalKey());
      _expansionControllers.putIfAbsent(group.tag, () => ExpansibleController());
    }
    return SafeArea(
      child: Scaffold(
        body: CustomScrollView(
          controller: _scrollController,
          slivers: [
            // 顶部 AppBar（固定）
            SliverAppBar(
              // pinned: true, // 关键：滚动时固定在顶部
              floating: true,
              title: Text('节点管理'),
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
                  onPressed: () {
                    ref.read(proxiesPageViewModelProvider.notifier).testGroup();
                  },
                ),
              ],
            ),
            SliverToBoxAdapter(
              child: _buildGoupControlView(context),
            ), // AppBar 和 StickyHeader 之间的间距
            // 固定在 AppBar 下方的视图
            SliverPersistentHeader(
              pinned: true, // 关键：滚动时固定
              delegate: _StickyHeaderDelegate(
                minHeight: 71,
                maxHeight: 71,
                child: _buildTopGroupView(),
              ),
            ),

            // 可滚动的内容列表
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) => _buildListItemView(index),
                childCount: _proxiesPageState.groups.length,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 构建代理组列表项
  Widget _buildListItemView(int index) {
    final group = _proxiesPageState.groups[index];
    ClientGroupItem? selectedItem;
    if (group.selected.isNotEmpty) {
      selectedItem = group.items?.firstWhereOrNull((item) => item.tag == group.selected);
    }
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.onSurface.withAlpha(128)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ExpansionTile(
        key: _groupKeys[group.tag],
        controller: _expansionControllers[group.tag],
        initiallyExpanded: group.isExpand,
        backgroundColor: Theme.of(context).splashColor.withAlpha(32),
        collapsedBackgroundColor: Theme.of(context).splashColor.withAlpha(32),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onExpansionChanged: (value) => ref
            .read(proxiesPageViewModelProvider.notifier)
            .setGroupExpand(groupTag: group.tag, isExpanded: value),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
              decoration: BoxDecoration(
                color: Theme.of(context).splashColor,
                borderRadius: BorderRadius.circular(4.0),
              ),
              child: Text(group.type.toUpperCase(), style: Theme.of(context).textTheme.bodySmall),
            ),
            const SizedBox(width: 4),
            Flexible(child: Text(group.tag, maxLines: 1, overflow: TextOverflow.ellipsis)),
            const SizedBox(width: 4),
            Text('(${group.items?.length ?? 0})'),
          ],
        ),
        subtitle: selectedItem == null
            ? null
            : Row(
                children: [
                  Container(
                    padding: EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
                    decoration: BoxDecoration(
                      color: Theme.of(context).splashColor,
                      borderRadius: BorderRadius.circular(4.0),
                    ),
                    child: Center(
                      child: Text(
                        selectedItem.urlTestTime == 0
                            ? ' -- '
                            : selectedItem.urlTestDelay.toString(),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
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
                ],
              ),
        children: [
          Divider(
            height: 8,
            color: Theme.of(context).colorScheme.onSurface.withAlpha(64),
            thickness: 1,
            indent: 12,
            endIndent: 12,
          ),
          SettingsStorage().proxiesViewMode == 0
              ? GridView.builder(
                  padding: EdgeInsets.symmetric(horizontal: 8.0),
                  shrinkWrap: true,
                  physics: NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 315,
                    childAspectRatio: 4,
                    crossAxisSpacing: 4,
                    mainAxisSpacing: 4,
                  ),
                  itemCount: group.items?.length ?? 0,
                  itemBuilder: (context, index) => ProxyItemOfGrid(
                    context: context,
                    ref: ref,
                    group: group,
                    item: group.items![index],
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  physics: NeverScrollableScrollPhysics(),
                  itemCount: group.items?.length ?? 0,
                  itemBuilder: (context, index) => ProxyItemOfList(
                    context: context,
                    ref: ref,
                    group: group,
                    item: group.items![index],
                  ),
                ),
        ],
      ),
    );
  }

  Widget _buildGoupControlView(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    NormalButton(
                      onPressed: () {
                        for (final entry in _expansionControllers.entries) {
                          entry.value.expand();
                        }
                      },
                      child: Row(
                        children: [
                          Icon(Symbols.expand_content, size: 16),
                          SizedBox(width: 4),
                          Text(
                            '全部展开',
                            style: TextStyle(
                              fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: 8),
                    NormalButton(
                      onPressed: () {
                        for (final entry in _expansionControllers.entries) {
                          entry.value.collapse();
                        }
                      },
                      child: Row(
                        children: [
                          Icon(Symbols.collapse_content, size: 16),
                          SizedBox(width: 4),
                          Text(
                            '全部收起',
                            style: TextStyle(
                              fontSize: Theme.of(context).textTheme.bodySmall?.fontSize,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _scrollToGroup(String tag) async {
    final key = _groupKeys[tag];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      return;
    }

    // 收起所有已构建的分组，减小内容高度使目标分组进入视口
    for (final entry in _expansionControllers.entries) {
      final groupKey = _groupKeys[entry.key];
      if (groupKey?.currentContext != null) {
        entry.value.collapse();
      }
    }

    // 等待收起动画完成后再精确定位
    // 第一次等收起的布局生效
    await WidgetsBinding.instance.endOfFrame;
    // 第二次等 SliverChildBuilderDelegate 根据新的内容高度构建目标分组
    await WidgetsBinding.instance.endOfFrame;
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  Widget _buildTopGroupView() {
    final groups = _proxiesPageState.groups;
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: groups
                  .map(
                    (e) => Container(
                      margin: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                      child: Material(
                        shape: CircleBorder(),
                        clipBehavior: Clip.antiAlias, // 关键：让水波纹不超出圆形
                        color: Theme.of(context).splashColor,
                        child: InkWell(
                          onTap: () => _scrollToGroup(e.tag),
                          borderRadius: BorderRadius.circular(50),
                          child: CircleAvatar(
                            radius: 25,
                            backgroundColor: Colors.transparent,

                            child: Text(
                              e.tag.substring(0, 2),
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Divider(height: 1),
        ],
      ),
    );
  }
}

class ProxyItemOfList extends StatelessWidget {
  const ProxyItemOfList({
    super.key,
    required this.context,
    required this.ref,
    required this.group,
    required this.item,
  });

  final BuildContext context;
  final WidgetRef ref;
  final ClientGroup group;
  final ClientGroupItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.onSurface.withAlpha(128)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        title: Row(
          children: [Expanded(child: Text(item.tag, maxLines: 1, overflow: TextOverflow.ellipsis))],
        ),
        subtitle: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
              decoration: BoxDecoration(
                color: Theme.of(context).splashColor,
                borderRadius: BorderRadius.circular(4.0),
              ),
              child: Text(
                item.urlTestTime == 0 ? ' -- ' : item.urlTestDelay.toString(),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
              decoration: BoxDecoration(
                color: Theme.of(context).splashColor,
                borderRadius: BorderRadius.circular(4.0),
              ),
              child: Text(item.type.toUpperCase(), style: Theme.of(context).textTheme.bodySmall),
            ),
          ],
        ),
        onTap: group.selectable
            ? () => ref
                  .read(proxiesPageViewModelProvider.notifier)
                  .selectProxy(groupTag: group.tag, outboundTag: item.tag)
            : null,
        trailing: group.selected == item.tag
            ? Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary)
            : null,
      ),
    );
  }
}

class ProxyItemOfGrid extends StatelessWidget {
  const ProxyItemOfGrid({
    super.key,
    required this.context,
    required this.ref,
    required this.group,
    required this.item,
  });

  final BuildContext context;
  final WidgetRef ref;
  final ClientGroup group;
  final ClientGroupItem item;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: group.selected == item.tag
          ? Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 1)
          : Theme.of(context).colorScheme.surfaceBright,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: group.selectable
            ? () => ref
                  .read(proxiesPageViewModelProvider.notifier)
                  .selectProxy(groupTag: group.tag, outboundTag: item.tag)
            : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 4.0),
          // decoration: BoxDecoration(
          //   border: Border.all(color: Theme.of(context).colorScheme.onSurface.withAlpha(128)),
          //   borderRadius: BorderRadius.circular(12),
          // ),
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
                  item.urlTestTime == 0 ? ' -- ' : item.urlTestDelay.toString(),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
          // child: Column(
          //   mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          //   crossAxisAlignment: CrossAxisAlignment.start,
          //   children: [
          //     Text(
          //       item.tag,
          //       maxLines: 1,
          //       overflow: TextOverflow.ellipsis,
          //       style: Theme.of(context).textTheme.bodySmall,
          //     ),
          //     Row(
          //       children: [
          //         Container(
          //           padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
          //           decoration: BoxDecoration(
          //             color: Theme.of(context).splashColor.withValues(alpha: 0.2),
          //             borderRadius: BorderRadius.circular(4.0),
          //           ),
          //           child: Text(
          //             item.urlTestTime == 0 ? ' -- ' : item.urlTestDelay.toString(),
          //             style: Theme.of(context).textTheme.bodySmall,
          //           ),
          //         ),
          //         const SizedBox(width: 4),
          //         Container(
          //           padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
          //           decoration: BoxDecoration(
          //             color: Theme.of(context).splashColor.withValues(alpha: 0.2),
          //             borderRadius: BorderRadius.circular(4.0),
          //           ),
          //           child: Text(
          //             item.type.toUpperCase(),
          //             style: Theme.of(context).textTheme.bodySmall,
          //           ),
          //         ),
          //       ],
          //     ),
          //   ],
          // ),
        ),
      ),
    );
  }
}

class _StickyHeaderDelegate extends SliverPersistentHeaderDelegate {
  final double minHeight;
  final double maxHeight;
  final Widget child;

  _StickyHeaderDelegate({required this.minHeight, required this.maxHeight, required this.child});

  @override
  double get minExtent => minHeight;

  @override
  double get maxExtent => maxHeight;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return SizedBox.expand(child: child);
  }

  @override
  bool shouldRebuild(_StickyHeaderDelegate oldDelegate) {
    return maxHeight != oldDelegate.maxHeight ||
        minHeight != oldDelegate.minHeight ||
        child != oldDelegate.child;
  }
}
