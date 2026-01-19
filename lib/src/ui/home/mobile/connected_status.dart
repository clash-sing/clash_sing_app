import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ConnectedStatus extends ConsumerWidget {
  const ConnectedStatus({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncStatus = ref.watch(connectedStreamProvider);
    if (asyncStatus.value == null) {
      return const SizedBox.shrink();
    }
    final status = asyncStatus.value!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: _buildItemCard(
                label: S.of(context).speed,
                title1: S.of(context).download,
                value1: BytesFormat.formatSpeed(status.downlink),
                title2: S.of(context).upload,
                value2: BytesFormat.formatSpeed(status.uplink),
              ),
            ),
            Expanded(
              child: _buildItemCard(
                label: S.of(context).totalData,
                title1: S.of(context).download,
                value1: BytesFormat.format(status.downlinkTotal),
                title2: S.of(context).upload,
                value2: BytesFormat.format(status.uplinkTotal),
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _buildItemCard(
                label: S.of(context).connections,
                title1: S.of(context).connectionIn,
                value1: status.connectionsIn.toString(),
                title2: S.of(context).connectionOut,
                value2: status.connectionsOut.toString(),
              ),
            ),
            Expanded(
              child: _buildItemCard(
                label: S.of(context).status,
                title1: S.of(context).memory,
                value1: BytesFormat.format(status.memory),
                title2: S.of(context).threads,
                value2: status.goroutines.toString(),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildItemCard({
    required String label,
    required String title1,
    required String value1,
    required String title2,
    required String value2,
  }) {
    return Card(
      child: DefaultTextStyle.merge(
        style: TextStyle(fontSize: 12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
          child: Column(
            spacing: 4.0,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 16)),
              Row(
                children: [
                  Expanded(
                    child: Text(title1, maxLines: 1, overflow: TextOverflow.ellipsis,),
                  ),
                  SizedBox(width: 8.0),
                  Text(value1, style: TextStyle(fontWeight: FontWeight.bold),),
                ],
              ),
              Row(
                children: [
                  Expanded(
                    child: Text(title2, maxLines: 1, overflow: TextOverflow.ellipsis,),
                  ),
                  SizedBox(width: 8.0),
                  Text(value2, style: TextStyle(fontWeight: FontWeight.bold),),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
