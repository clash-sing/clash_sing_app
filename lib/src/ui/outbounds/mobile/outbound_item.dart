import 'package:flutter/material.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class OutboundItem extends StatelessWidget {
  final Outbound outbound;
  final ClientGroupItem? clientGroupItem;

  const OutboundItem({required this.outbound, this.clientGroupItem, super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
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
                    ? Text(clientGroupItem!.urlTestDelay.toString(), style: TextStyle(fontSize: 12))
                    : Container(),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
