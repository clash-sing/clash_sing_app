import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:flutter/foundation.dart' show listEquals;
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

/// 主页「快速切换」列出的项：嵌套的代理组全部留着（排在前面），节点只留选中的那个和测得最快的 [count] 个。
///
/// 选中的节点排在节点的最前，其余按延迟从低到高。测通的不够 [count] 个时，没测过的按传进来的顺序补上；
/// 测过但没测通的不列（换过去也走不通）。节点不多于 [count] + 1 个时原样返回。
///
/// [failed] 判断节点是不是测速失败了（界面上写「超时」的）：内核删掉记录的、到点没回答而旧记录还在的，
/// 单看延迟分不出来。判为失败的不列，选中的那个除外。
List<ClientGroupItem> quickPicks(
  List<ClientGroupItem> items, {
  required String selected,
  required bool Function(String type) isGroup,
  bool Function(ClientGroupItem node)? failed,
  int count = 8,
}) {
  final groups = [for (final i in items) if (isGroup(i.type)) i];
  final nodes = [for (final i in items) if (!isGroup(i.type)) i];
  if (nodes.length <= count + 1) return List.of(items);
  final current = [for (final n in nodes) if (n.tag == selected) n];
  final rest = [for (final n in nodes) if (n.tag != selected && !(failed?.call(n) ?? false)) n];
  final fast = [for (final n in rest) if (n.urlTestTime != 0 && n.urlTestDelay > 0) n]
    ..sort((a, b) => a.urlTestDelay.compareTo(b.urlTestDelay));
  final untested = [for (final n in rest) if (n.urlTestTime == 0) n];
  return [...groups, ...current, ...[...fast, ...untested].take(count)];
}

/// 节点页的搜索：留下名字里含 [query] 的项，不分大小写，顺序不变。
///
/// [query] 里用空格隔开的几个词都要出现（「香港 iepl」）。空的搜索词留下全部。
/// 返回新列表，不改 [items]。
List<ClientGroupItem> filterGroupItems(List<ClientGroupItem> items, String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return List.of(items);
  return [
    for (final item in items)
      if (words.every(item.tag.toLowerCase().contains)) item,
  ];
}

/// 节点列表的顺序，测速期间可以保持不变。
///
/// 逐个测速的结果一个一个回来。按延迟排序时每回来一个就重排的话，行在手指底下换位置，点下去的
/// 可能是刚挪过来的另一个节点。所以测速期间沿用上一次的顺序，测完再排。
///
/// 只有按延迟排序时才保持：配置的原始顺序和名称顺序不受延迟影响，测速期间照常排。
class ProxiesOrder {
  /// 每个分组上一次返回的顺序，和当时的排序方式。
  final Map<String, ({ProxiesSortMode mode, List<String> tags})> _last = {};

  final Map<String, int> _turns = {};

  /// [group] 这一组的先后变过几次。只数排序方式没换、顺序自己变了的（测速结果回来）；用户换排序方式不算。
  int turnOf(String group) => _turns[group] ?? 0;

  /// 按 [sortMode] 排 [group] 这一组的 [items]，返回新列表。[hold] 为真、按延迟排序时保持
  /// 上一次的顺序：新出现的成员排在最后，之后的位置也固定。没有上一次、或者排序方式换了，
  /// 照常重新排。
  List<ClientGroupItem> sort(String group, List<ClientGroupItem>? items, ProxiesSortMode sortMode, {required bool hold}) {
    var sorted = sortGroupItems(items, sortMode);
    final last = _last[group];
    if (hold && sortMode == ProxiesSortMode.delay && last != null && last.mode == sortMode) {
      final byTag = {for (final item in sorted) item.tag: item};
      sorted = [for (final tag in last.tags) ?byTag.remove(tag), ...byTag.values];
    }
    final tags = [for (final item in sorted) item.tag];
    if (last != null && last.mode == sortMode && !listEquals(last.tags, tags)) _turns[group] = turnOf(group) + 1;
    _last[group] = (mode: sortMode, tags: tags);
    return sorted;
  }
}
