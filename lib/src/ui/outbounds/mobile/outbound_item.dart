import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_colors.dart';
import 'package:clash_sing_app/src/utils/latency_color_util.dart';
import 'package:flutter/material.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class OutboundItem extends StatelessWidget {
  final Outbound outbound;
  final ClientGroupItem? clientGroupItem;
  final bool isSelected;

  const OutboundItem({required this.outbound, this.clientGroupItem, this.isSelected = false, super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      color: isSelected ? Theme.of(context).colorScheme.inversePrimary : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4.0)),
      child: Padding(
        padding: EdgeInsets.all(4.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(outbound.tag, style: TextStyle(fontSize: 12)),
            Row(
              children: [
                Text(outbound.type, style: TextStyle(fontSize: 12)),
                Expanded(child: Container()),
                clientGroupItem != null
                    ? _buildTestDelay(context, clientGroupItem!)
                    : Container(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTestDelay(BuildContext context, ClientGroupItem item) {
    final appColors = Theme.of(context).extension<AppColors>()!;
    return Container(
      constraints: const BoxConstraints(minWidth: 4 * 12.0),
      decoration: BoxDecoration(
        color: LatencyColorUtil.getColor(item.urlTestDelay, appColors),
        shape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(4.0),
      ),
      alignment: Alignment.center,
      child: Text(
        item.urlTestDelay == 0 ? '  ${S.of(context).testing}  ': '${item.urlTestDelay}',
        style: TextStyle(fontSize: 12, color: Colors.white),
      ),
    );
  }
}
