import 'package:flutter_sing_box/flutter_sing_box.dart';

extension SingBoxExt on SingBox {
  List<Outbound> get groups {
    return outbounds
        .where(
          (outbound) =>
              outbound.type == OutboundType.selector || outbound.type == OutboundType.urltest,
        )
        .toList();
  }
}
