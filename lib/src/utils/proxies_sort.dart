import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 按指定方式返回节点列表的排序副本,不修改传入的原列表
/// ([ProxiesSortMode.def] 时保持订阅配置的原始顺序)。
List<ClientGroupItem> sortGroupItems(
  List<ClientGroupItem>? items,
  ProxiesSortMode sortMode,
) {
  final list = List<ClientGroupItem>.of(items ?? const []);
  switch (sortMode) {
    case ProxiesSortMode.def:
      break;
    case ProxiesSortMode.name:
      list.sort((a, b) => a.tag.toLowerCase().compareTo(b.tag.toLowerCase()));
    case ProxiesSortMode.delay:
      list.sort((a, b) {
        // 未测过速的节点没有有效延迟,统一排在已测速节点之后
        final aTested = a.urlTestTime != 0;
        final bTested = b.urlTestTime != 0;
        if (aTested != bTested) return aTested ? -1 : 1;
        if (!aTested) return 0;
        final cmp = a.urlTestDelay.compareTo(b.urlTestDelay);
        if (cmp != 0) return cmp;
        // 延迟相同按名称排序,保证结果稳定
        return a.tag.toLowerCase().compareTo(b.tag.toLowerCase());
      });
  }
  return list;
}
