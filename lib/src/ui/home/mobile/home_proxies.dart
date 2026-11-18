import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/ui/widgets/latency_icon.dart';
import 'package:clash_sing_app/src/ui/widgets/latency_label.dart';
import 'package:clash_sing_app/src/ui/widgets/normal_button.dart';
import 'package:clash_sing_app/src/ui/widgets/square_button.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/widget_previews.dart';
import 'package:go_router/go_router.dart';

class HomeProxies extends StatefulWidget {
  const HomeProxies({super.key});

  @override
  State<HomeProxies> createState() => _HomeProxiesState();
}

class _HomeProxiesState extends State<HomeProxies> {
  late HomeProxiesState _homeProxiesState;

  @override
  Widget build(BuildContext context) {
    _homeProxiesState = context.watch<HomeProxiesCubit>().state;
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
          Text(S.of(context).selectedProxy, style: TextStyle(fontWeight: FontWeight.bold)),
          Expanded(child: Container()),
          // SquareButton(icon: Icons.settings, onPressed: () {}),
          SizedBox(width: 12.0),
          NormalButton(
            onPressed: () => context.go(AppRouter.proxies),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.list_outlined),
                SizedBox(width: 8.0),
                Text(S.of(context).allProxies),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMiddleView(BuildContext context) {
    String? selectedGroupTag = context.read<HomeProxiesCubit>().getSelectedGroup();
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
                // 与节点页同一个判据：没有测速结果显示「--」，不显示「0ms」
                child: LatencyLabel(
                  urlTestTime: _homeProxiesState.selectedGroupItem?.urlTestTime ?? 0,
                  urlTestDelay: _homeProxiesState.selectedGroupItem?.urlTestDelay ?? 0,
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
            LatencyIcon(
              // 没有测速结果时按「未知」画灰色信号格
              latency: _homeProxiesState.selectedGroupItem?.urlTestTime == 0
                  ? null
                  : _homeProxiesState.selectedGroupItem?.urlTestDelay,
            ),
          ],
        ),
        trailing: SquareButton(
          icon: Icons.speed,
          tooltip: S.of(context).testLatency,
          onPressed: selectedGroupTag?.isNotEmpty != true
              ? null
              : () {
                  context.read<GroupCubit>().testGroup(groupTag: selectedGroupTag);
                },
        ),
      ),
    );
  }

  Widget _buildBottomView(BuildContext context) {
    String? selectedGroupTag = context.read<HomeProxiesCubit>().getSelectedGroup();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: Row(
            children: [
              Text(S.of(context).proxyGroup),
              Expanded(child: Container()),
              SquareButton(
                icon: Icons.speed,
                tooltip: S.of(context).testGroupLatency,
                onPressed: selectedGroupTag?.isNotEmpty != true
                    ? null
                    : () {
                        context.read<GroupCubit>().testGroup();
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
            value: context.read<HomeProxiesCubit>().getSelectedGroupOrOutbound(),
            items: _homeProxiesState.allOutbounds
                .map(
                  (item) => DropdownMenuItem(
                    value: item.tag,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12.0),
                      child: Text(
                        '${item.tag} ${item.groupOutbounds?.isNotEmpty == true ? "(${item.groupOutbounds!.length})" : ""}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                )
                .toList(),
            onChanged: (String? value) {
              context.read<HomeProxiesCubit>().changeOutbound(value!);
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
          connected: Colors.green,
        ),
      ],
    ),
    child: const HomeProxies(),
  );
}
