import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/ui/home/vm/home_proxies_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/latency_icon.dart';
import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
import 'package:clash_sing_app/src/vm/group_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeProxies extends ConsumerStatefulWidget {
  const HomeProxies({super.key});

  @override
  ConsumerState<HomeProxies> createState() => _HomeProxiesState();
}

class _HomeProxiesState extends ConsumerState<HomeProxies> {
  late HomeProxiesState _homeProxiesState;

  @override
  Widget build(BuildContext context) {
    _homeProxiesState = ref.watch(homeProxiesVMProvider);
    if (_homeProxiesState.selectedGroupItem == null && _homeProxiesState.outboundGroups.isEmpty) {
      return SizedBox.shrink();
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_homeProxiesState.selectedGroupItem != null) ...[
          _buildTopView(context),
          SizedBox(height: 8.0),
          _buildMiddleView(context),
          SizedBox(height: 12.0),
        ],
        _buildBottomView(context),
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
    String? selectedGroupTag = ref.read(homeProxiesVMProvider.notifier).getSelectedGroup();
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        title: Text(
          _homeProxiesState.selectedGroupItem?.tag ?? '--',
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
                  _homeProxiesState.selectedGroupItem?.urlTestDelay == null
                      ? ' -- '
                      : _homeProxiesState.selectedGroupItem!.urlTestDelay.toString(),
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
                  _homeProxiesState.selectedGroupItem?.type.toUpperCase() ?? ' -- ',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
            SizedBox(width: 8.0),
            LatencyIcon(latency: _homeProxiesState.selectedGroupItem?.urlTestDelay),
          ],
        ),
        trailing: SquareButton(
          icon: Icons.speed,
          onPressed: selectedGroupTag?.isNotEmpty != true
              ? null
              : () {
                  ref.read(groupVMProvider.notifier).testGroup(selectedGroupTag!);
                },
        ),
      ),
    );
  }

  Widget _buildBottomView(BuildContext context) {
    String? selectedGroupTag = ref.read(homeProxiesVMProvider.notifier).getSelectedGroup();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: Row(
            children: [
              Text('代理组'),
              Expanded(child: Container()),
              SquareButton(
                icon: Icons.sync,
                onPressed: selectedGroupTag?.isNotEmpty != true
                    ? null
                    : () {
                        ref.read(groupVMProvider.notifier).testGroup(selectedGroupTag!);
                      },
              ),
            ],
          ),
        ),
        SizedBox(height: 8.0),
        InputDecorator(
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8.0)),
            contentPadding: EdgeInsets.zero,
          ),
          child: DropdownButton<String>(
            isExpanded: true,
            underline: SizedBox(),
            value: ref.read(homeProxiesVMProvider.notifier).getSelectedGroupOrOutbound(),
            items: _homeProxiesState.allOutbounds
                .map(
                  (item) => DropdownMenuItem(
                    value: item.tag,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      child: Text(
                        '${item.tag} ${item.outbounds?.isNotEmpty == true ? "(${item.outbounds!.length})" : ""}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                )
                .toList(),
            onChanged: (String? value) {
              ref.read(homeProxiesVMProvider.notifier).changeOutbound(value!);
            },
          ),
        ),
      ],
    );
  }
}

@Preview(name: 'Preview HomeProxies')
Widget preview() {
  return Theme(
    data: ThemeData().copyWith(
      extensions: [
        AppColors(
          latencyLow: Colors.green,
          latencyMedium: Colors.orange,
          latencyHigh: Colors.red,
          latencyError: Colors.redAccent,
          latencyUnknown: Colors.grey,
          logDebug: Colors.grey,
          logInfo: Colors.blue,
          logWarn: Colors.orange,
          logError: Colors.red,
          downloadSpeed: Colors.blue,
          uploadSpeed: Colors.green,
        ),
      ],
    ),
    child: const HomeProxies(),
  );
}
