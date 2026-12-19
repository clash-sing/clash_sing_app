import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:collection/collection.dart';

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

  /// 带成员的代理分组（selector / urltest）的 tag，按配置里的顺序
  List<String> get usableGroupTags => [
    for (final outbound in outbounds)
      if (outbound.groupOutbounds?.isNotEmpty == true) outbound.tag,
  ];

  /// 去向是「代理」的附加规则默认走哪个组：`route.final` 指向的组；它不是代理分组
  /// （例如 direct）时用第一个带成员的组。一个组都没有时是 `route.final` 本身
  String? get ruleDefaultGroup {
    final tags = usableGroupTags;
    return tags.isEmpty || tags.contains(route.final_) ? route.final_ : tags.first;
  }

  /// 获取默认的代理分组，优先使用 route.final 指定的分组，否则使用第一个分组
  String get defaultGroup {
    if (route.final_?.isNotEmpty == true) {
      final tag = outbounds.firstWhereOrNull((outbound) => outbound.tag == route.final_)?.tag;
      if (tag != null) {
        return tag;
      }
    }
    return groups.first.tag;
  }
}

/// 组出站成员访问：`outbounds` 字段只存在于 selector/urltest 判别子类上，
/// 经 switch 收窄统一暴露，避免各消费方重复做类型判断。
extension OutboundGroupExt on Outbound {
  /// 组出站（selector/urltest）的成员 tag 列表；非组出站返回 null
  List<String>? get groupOutbounds => switch (this) {
        SelectorOutbound(:final outbounds) => outbounds,
        UrltestOutbound(:final outbounds) => outbounds,
        _ => null,
      };
}
