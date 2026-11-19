/// 节点名拆成的两行。
class NodeName {
  const NodeName(this.primary, [this.secondary]);

  /// 主行：国旗、地区、编号。
  final String primary;

  /// 副行：其余各段用「·」连起来；没有就是 null。
  final String? secondary;
}

/// 把机场常见的「地区 编号 | 说明 | 说明」拆成主行和副行。
///
/// 只认「|」这一种分隔符。拆分只用在显示上，不改节点名本身。
NodeName splitNodeName(String name) {
  final parts = name.split('|').map((e) => e.trim()).toList();
  if (parts.length < 2 || parts.first.isEmpty) return NodeName(name.trim());
  final rest = parts.skip(1).where((e) => e.isNotEmpty).toList();
  return NodeName(parts.first, rest.isEmpty ? null : rest.join(' · '));
}

/// [names] 里有没有别的名字主行（「|」前面的部分）和 [name] 的一样。
/// 例如「香港 | IEPL」和「香港 | 流媒体」：只写主行时分不开。
bool sharesPrimaryName(Iterable<String> names, String name) {
  final primary = splitNodeName(name).primary;
  return names.any((other) => other != name && splitNodeName(other).primary == primary);
}
