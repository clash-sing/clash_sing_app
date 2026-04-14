import 'package:clash_sing_app/src/ui/home/vm/home_page_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
import 'package:clash_sing_app/src/vm/group_vm.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class HomeProxies extends ConsumerStatefulWidget {
  const HomeProxies({super.key});

  @override
  ConsumerState<HomeProxies> createState() => _HomeProxiesState();
}

class _HomeProxiesState extends ConsumerState<HomeProxies> {
  ClientGroupItem? _groupItem;
  ClientGroup? _group;

  void _setClientGroupItem(GroupState groupState) {
    if (groupState.groups.isNotEmpty) {
      for (var group in groupState.groups) {
        final selectedGroupItem = group.items?.firstWhereOrNull(
          (item) => item.tag == group.selected,
        );
        if (selectedGroupItem != null &&
            selectedGroupItem.type != OutboundType.selector &&
            selectedGroupItem.type != OutboundType.urltest) {
          _group = group;
          _groupItem = selectedGroupItem;
          return;
        }
      }
      debugPrint(groupState.groups.toString());
    } else {
      _group = null;
      _groupItem = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final groupState = ref.watch(groupVMProvider);
    if (groupState.groups.isEmpty) {
      return SizedBox.shrink();
    }
    _setClientGroupItem(groupState);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildTopView(context),
        SizedBox(height: 8.0),
        _buildMiddleView(context),
        SizedBox(height: 12.0),
        _buildBottomView(context, groupState),
      ],
    );
  }

  Widget _buildTopView(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8.0),
      child: Row(
        children: [
          Text('节点选择', style: TextStyle(fontWeight: FontWeight.bold)),
          Expanded(child: Container()),
          SquareButton(icon: Icons.sync, onPressed: () {}),
          SizedBox(width: 12.0),
          SquareButton(icon: Icons.settings, onPressed: () {}),
          SizedBox(width: 12.0),
          MaterialButton(
            height: 32.0,
            onPressed: () {},
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8.0),
              side: BorderSide(color: Theme.of(context).colorScheme.onSurface, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.list_outlined, size: 16.0),
                SizedBox(width: 8.0),
                Text('全部节点', style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiddleView(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        // leading: Icon(Icons.flag, color: Colors.red),
        title: Text(
          _groupItem?.tag ?? '--',
          style: Theme.of(context).textTheme.bodyMedium,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Row(
          children: [
            Container(
              padding: EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
              decoration: BoxDecoration(
                color: Theme.of(context).splashColor,
                borderRadius: BorderRadius.circular(4.0),
              ),
              child: Center(
                child: Text(
                  _groupItem?.urlTestDelay.toString() ?? '--',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
            SizedBox(width: 8.0),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 4.0, vertical: 2.0),
              decoration: BoxDecoration(
                color: Theme.of(context).splashColor,
                borderRadius: BorderRadius.circular(4.0),
              ),
              child: Center(
                child: Text(
                  _groupItem?.type.toUpperCase() ?? '--',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
            SizedBox(width: 8.0),
            Icon(Icons.signal_cellular_alt),
          ],
        ),
        trailing: SquareButton(
          icon: Icons.speed,
          onPressed: _group == null
              ? null
              : () {
                  ref.read(groupVMProvider.notifier).testGroup(_group!.tag);
                },
        ),
      ),
    );
  }

  Widget _buildBottomView(BuildContext context, GroupState groupState) {
    ClientGroup defaultGroup = groupState.groups.firstWhere(
      (group) => group.tag == groupState.defaultGroup,
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8.0),
          child: Row(
            children: [
              Text('代理组'),
              Expanded(child: Container()),
              SquareButton(icon: Icons.sync, onPressed: () {}),
            ],
          ),
        ),
        SizedBox(height: 8.0),
        Container(
          padding: EdgeInsets.symmetric(horizontal: 8.0),
          child: InputDecorator(
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8.0)),
              contentPadding: EdgeInsets.zero,
            ),
            child: DropdownButton<String>(
              isExpanded: true,
              underline: SizedBox(),
              value: _group?.tag == groupState.defaultGroup ? _group?.selected : _group?.tag,
              items: defaultGroup.items!
                  .map(
                    (item) => DropdownMenuItem(
                      value: item.tag,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12.0),
                        child: Text(item.tag, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (String? value) {
                if (value != groupState.defaultGroup) {
                  ref
                      .read(groupVMProvider.notifier)
                      .selectOutbound(groupState.defaultGroup!, value!);
                }
              },
            ),
          ),
        ),
      ],
    );
  }
}
