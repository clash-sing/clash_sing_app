import 'package:clash_sing_app/src/ui/proxies/vm/proxies_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/circle_button.dart';
import 'package:clash_sing_app/src/ui/widgets/normal_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_symbols_icons/symbols.dart';

class ProxiesPageMobile extends ConsumerStatefulWidget {
  const ProxiesPageMobile({super.key});

  @override
  ConsumerState<ProxiesPageMobile> createState() => _ProxiesPageMobileState();
}

class _ProxiesPageMobileState extends ConsumerState<ProxiesPageMobile> {
  late ProxiesState _proxiesState;

  @override
  Widget build(BuildContext context) {
    _proxiesState = ref.watch(proxiesViewModelProvider);
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // 顶部 AppBar（固定）
          SliverAppBar(
            pinned: true, // 关键：滚动时固定在顶部
            title: Text('节点管理'),
            actions: [CircleButton(icon: Icons.sync, onPressed: () {})],
          ),
          SliverToBoxAdapter(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Row(
                    children: [
                      Text(
                        '规则组',
                        style: Theme.of(
                          context,
                        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            NormalButton(
                              onPressed: () {},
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
                            NormalButton(
                              onPressed: null,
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
                            NormalButton(
                              onPressed: null,
                              child: Row(
                                children: [
                                  Icon(Symbols.my_location, size: 16),
                                  SizedBox(width: 4),
                                  Text(
                                    '定位当前',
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
            ),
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
              (context, index) => ListTile(title: Text('Item $index')),
              childCount: 50,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopGroupView() {
    final groups =
        _proxiesState.singBox?.outbounds.takeWhile((item) => item.outbounds?.isNotEmpty == true) ??
        [];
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
                          onTap: () {
                            // Handle tap event
                            print('Tapped ${e.tag}');
                          },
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
