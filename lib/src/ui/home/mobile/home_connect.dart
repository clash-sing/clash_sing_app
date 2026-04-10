import 'package:clash_sing_app/src/ui/home/vm/home_connect_vm.dart';
import 'package:clash_sing_app/src/ui/home/vm/home_page_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class HomeConnect extends ConsumerWidget {
  const HomeConnect({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeState = ref.watch(homePageVMProvider);
    if (homeState.profile == null) {
      return SizedBox.shrink();
    } else {
      switch (homeState.proxyState) {
        case ProxyState.stopped:
        case ProxyState.starting:
          return _buildStopped(context, ref);
        case ProxyState .started:
          return Text('已断开');
        case ProxyState.stopping:
          return Text('已断开');
        case ProxyState.unknown:
          return Text('unknown');
      }
    }
  }

  Widget _buildStopped(BuildContext context, WidgetRef ref) {
    return Card(
      clipBehavior: Clip.antiAlias, // ⭐ 关键：让波纹不超出 Card 圆角边界
      child: InkWell(
        onTap: () {

        },
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            children: [
              SizedBox(height: 4,),
              Visibility(visible: false, maintainSize: true, maintainState: true, maintainAnimation: true, child: _buildIp(context, ref)),
              Row(
                children: [
                  Container(
                    padding: EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.onSurface.withAlpha(128),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.power_settings_new, size: 36, color: Theme.of(context).colorScheme.onPrimary,),
                  ),
                  SizedBox(width: 12,),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('点击链接', style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.bold)),
                        SizedBox(height: 8,),
                        Text('选择节点开始使用'),
                      ],
                    ),
                  ),
                ],
              ),
              SizedBox(height: 4,),
              _buildIp(context, ref),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIp(BuildContext context, WidgetRef ref) {
    return ref.watch(homeConnectVMProvider).when(data: (data) {
      return Row(
        mainAxisSize: MainAxisSize.max,
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(data?.flag?.toString() ?? '--'),
          SizedBox(width: 4,),
          Text(data?.ip ?? '--'),
        ],
      );
    }, error: (error, stackTrace) {
      return Text(error.toString());
    }, loading: () {
      return const CircularProgressIndicator();
    });
  }
}
