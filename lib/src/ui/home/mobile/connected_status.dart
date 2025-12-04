import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ConnectedStatus extends ConsumerWidget {
  const ConnectedStatus({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncStatus = ref.watch(connectedStreamProvider);
    if (asyncStatus.value ==  null) {
      return const SizedBox.shrink();
    }
    final status = asyncStatus.value!;
    return GridView.count(
      crossAxisCount: 2,
      childAspectRatio: 2 / 1,
      shrinkWrap: true,
      children: [
        _buildItemCard(
          label: 'Speed',
          title1: 'Download',
          value1: status.downlink.toString(),
          title2: 'Upload',
          value2: status.uplink.toString(),
        ),
        _buildItemCard(
          label: 'Total',
          title1: 'Download',
          value1: status.downlinkTotal.toString(),
          title2: 'Upload',
          value2: status.uplinkTotal.toString(),
        ),
        _buildItemCard(
          label: 'Connections',
          title1: 'In',
          value1: status.connectionsIn.toString(),
          title2: 'Out',
          value2: status.connectionsOut.toString(),
        ),
        _buildItemCard(
          label: 'Stats',
          title1: 'Memory',
          value1: status.memory.toString(),
          title2: 'Threads',
          value2: status.goroutines.toString(),
        ),
      ]
    );
  }

  Widget _buildItemCard({required String label, required String title1, required String value1, required String title2, required String value2}) {
    return Card(
      child: DefaultTextStyle.merge(
        style: TextStyle(fontSize: 12,),
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            mainAxisSize: MainAxisSize.max,
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: TextStyle(fontSize: 16,)),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(title1,),
                  Text(value1,),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(title2),
                  Text(value2,),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
