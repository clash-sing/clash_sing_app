import 'package:flutter/material.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

class OutboundItem extends StatelessWidget {
  final Outbound outbound;

  const OutboundItem({required this.outbound, super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(outbound.tag),
        Text(outbound.type),
      ],
    );
  }
}
