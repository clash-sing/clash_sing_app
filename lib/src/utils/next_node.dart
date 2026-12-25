import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 不是节点的出站：换节点时跳过。拒绝类的出站，安卓报 `block`，Windows（Clash API）报 `reject`。
const _notNodes = {OutboundType.selector, OutboundType.urltest, OutboundType.direct, 'block', 'reject'};

/// 「换一个」换到哪个节点：默认组 [group] 里按订阅顺序排在当前节点后面的那一个，到最后以后回到第一个。
///
/// 只在真实节点里换，跳过自动选择、子分组、直连和拒绝。没有下一个可换时返回 null：正在用的不是默认组里
/// 直接选中的节点，只有一个节点，或者是直连模式（换了也用不上）。
String? nextNodeOf(ClientGroup? group, {required String? clashMode}) {
  if (group == null || !group.selectable) return null;
  if (clashMode?.toLowerCase() == ClashMode.direct.toLowerCase()) return null;
  final nodes = [
    for (final item in group.items ?? const <ClientGroupItem>[])
      if (!_notNodes.contains(item.type)) item.tag,
  ];
  final index = nodes.indexOf(group.selected);
  if (index < 0 || nodes.length < 2) return null;
  return nodes[(index + 1) % nodes.length];
}
