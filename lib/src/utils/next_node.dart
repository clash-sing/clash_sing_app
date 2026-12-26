import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 不是节点的出站：换节点时跳过。拒绝类的出站，安卓报 `block`，Windows（Clash API）报 `reject`。
const _notNodes = {OutboundType.selector, OutboundType.urltest, OutboundType.direct, 'block', 'reject'};

/// 订阅里写流量和到期的条目，类型和普通节点一样，只能按名字认：名字里带这些字的，换节点时跳过。
const notNodeWords = ['剩余流量', '套餐到期', '到期时间', '过期时间', '距离下次重置', 'Traffic', 'Expire'];

bool _isInfo(String tag) {
  final name = tag.toLowerCase();
  return notNodeWords.any((word) => name.contains(word.toLowerCase()));
}

/// 「下一个节点」换到哪个节点：默认组 [group] 里按订阅顺序排在当前节点后面的那一个，到最后以后回到第一个。
///
/// 只在真实节点里换，跳过自动选择、子分组、直连、拒绝和写着流量、到期的条目。没有下一个可换时返回 null：正在用的不是默认组里
/// 直接选中的节点，只有一个节点，或者是直连模式（换了也用不上）。
String? nextNodeOf(ClientGroup? group, {required String? clashMode}) {
  if (group == null || !group.selectable) return null;
  if (clashMode?.toLowerCase() == ClashMode.direct.toLowerCase()) return null;
  final nodes = [
    for (final item in group.items ?? const <ClientGroupItem>[])
      if (!_notNodes.contains(item.type) && !_isInfo(item.tag)) item.tag,
  ];
  final index = nodes.indexOf(group.selected);
  if (index < 0 || nodes.length < 2) return null;
  return nodes[(index + 1) % nodes.length];
}
