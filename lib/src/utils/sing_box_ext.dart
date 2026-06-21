import 'package:collection/collection.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

extension SingBoxExt on SingBox {
  /// 获取所有的代理分组，包含 selector 和 urltest 类型的分组
  List<Outbound> get groups {
    return outbounds
        .where(
          (outbound) =>
              outbound.type == OutboundType.selector || outbound.type == OutboundType.urltest,
        )
        .toList();
  }

  /// 获取默认的代理分组，优先使用 routeFinal 指定的分组，否则使用第一个分组
  String get defaultGroup {
    if (route.routeFinal?.isNotEmpty == true) {
      final tag = outbounds.firstWhereOrNull((outbound) => outbound.tag == route.routeFinal)?.tag;
      if (tag != null) {
        return tag;
      }
    }
    return groups.first.tag;
  }
}
