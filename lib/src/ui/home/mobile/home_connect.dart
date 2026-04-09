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
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Row(
          children: [
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(Icons.power_settings_new, size: 36,),
            ),
            SizedBox(width: 12,),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('点击链接', style: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.bold)),
                Text('选择节点开始使用'),
              ],
            ),
            ref.watch(homeConnectVMProvider).when(data: (data) {
              return Text(data?.flag?.toString() ?? '--');
            }, error: (error, stackTrace) {
              return Text(error.toString());
            }, loading: () {
              return const CircularProgressIndicator();
            })
          ],
        ),
      ),
    );
  }

}
