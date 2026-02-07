import 'package:flutter/material.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class OutboundItem extends StatelessWidget {
  final Outbound outbound;

  const OutboundItem({required this.outbound, super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(4.0),
      ),
      child: Padding(
        padding: EdgeInsets.all(8.0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(outbound.tag, style: TextStyle(fontSize: 12),),
            Text(outbound.type, style: TextStyle(fontSize: 12),),
          ],
        ),
      ),
    );
  }
}
