import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/utils/proxies_sort.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

ClientGroupItem item(
  String tag, {
  int urlTestTime = 0,
  int urlTestDelay = 0,
}) =>
    ClientGroupItem(
      tag: tag,
      type: 'vmess',
      urlTestTime: urlTestTime,
      urlTestDelay: urlTestDelay,
    );

void main() {
  group('sortGroupItems', () {
    test('默认模式保持订阅配置的原始顺序', () {
      final items = [item('C'), item('A'), item('B')];
      final sorted = sortGroupItems(items, ProxiesSortMode.def);
      expect(sorted.map((e) => e.tag), ['C', 'A', 'B']);
    });

    test('名称模式按 tag 不区分大小写排序', () {
      final items = [item('banana'), item('Apple'), item('cherry'), item('Banana2')];
      final sorted = sortGroupItems(items, ProxiesSortMode.name);
      expect(sorted.map((e) => e.tag), ['Apple', 'banana', 'Banana2', 'cherry']);
    });

    test('延迟模式按延迟升序,未测速节点排最后', () {
      final items = [
        item('untested'),
        item('slow', urlTestTime: 1, urlTestDelay: 500),
        item('fast', urlTestTime: 1, urlTestDelay: 50),
        item('untested2'),
      ];
      final sorted = sortGroupItems(items, ProxiesSortMode.delay);
      expect(sorted.map((e) => e.tag), ['fast', 'slow', 'untested', 'untested2']);
    });

    test('延迟相同时按名称排序保证结果稳定', () {
      final items = [
        item('B', urlTestTime: 1, urlTestDelay: 100),
        item('A', urlTestTime: 1, urlTestDelay: 100),
      ];
      final sorted = sortGroupItems(items, ProxiesSortMode.delay);
      expect(sorted.map((e) => e.tag), ['A', 'B']);
    });

    test('排序不修改传入的原始列表', () {
      final items = [item('C'), item('A'), item('B')];
      sortGroupItems(items, ProxiesSortMode.name);
      expect(items.map((e) => e.tag), ['C', 'A', 'B']);
    });

    test('传入 null 返回空列表', () {
      expect(sortGroupItems(null, ProxiesSortMode.name), isEmpty);
    });
  });

  group('ProxiesOrder：测速期间保持顺序', () {
    ClientGroupItem node(String tag, int delay) =>
        ClientGroupItem(tag: tag, type: 'socks', urlTestTime: delay == 0 ? 0 : 1, urlTestDelay: delay);
    List<String> tags(List<ClientGroupItem> items) => [for (final i in items) i.tag];

    test('保持时按上一次的顺序；不保持时重新排', () {
      final order = ProxiesOrder();
      expect(tags(order.sort('g', [node('a', 10), node('b', 20)], ProxiesSortMode.delay, hold: false)), ['a', 'b']);
      final next = [node('a', 90), node('b', 20)];
      final held = order.sort('g', next, ProxiesSortMode.delay, hold: true);
      expect(tags(held), ['a', 'b']);
      expect(held.first.urlTestDelay, 90, reason: '顺序不变，数字要用新的');
      expect(tags(order.sort('g', next, ProxiesSortMode.delay, hold: false)), ['b', 'a']);
    });

    test('第一次排、换了排序方式、别的分组：保持时也重新排', () {
      final order = ProxiesOrder();
      expect(tags(order.sort('g', [node('b', 10), node('a', 20)], ProxiesSortMode.name, hold: true)), ['a', 'b']);
      expect(tags(order.sort('g', [node('b', 10), node('a', 20)], ProxiesSortMode.delay, hold: true)), ['b', 'a']);
      expect(tags(order.sort('h', [node('d', 20), node('c', 10)], ProxiesSortMode.delay, hold: true)), ['c', 'd']);
    });

    test('保持时成员变了：少的去掉，新的排在最后', () {
      final order = ProxiesOrder();
      order.sort('g', [node('a', 10), node('b', 20), node('c', 30)], ProxiesSortMode.delay, hold: false);
      final held = order.sort('g', [node('d', 5), node('c', 1), node('a', 99)], ProxiesSortMode.delay, hold: true);
      expect(tags(held), ['a', 'c', 'd']);
    });

    test('默认排序不保持：两份配置有同名分组、同名节点而顺序不同时，按现在这份的顺序', () {
      final order = ProxiesOrder();
      order.sort('g', [node('a', 10), node('b', 20)], ProxiesSortMode.def, hold: false);
      final next = order.sort('g', [node('b', 20), node('a', 10)], ProxiesSortMode.def, hold: true);
      expect(tags(next), ['b', 'a'], reason: '默认排序沿用了上一份配置的顺序');
    });

    test('按名称排序不保持：新成员排在名称该在的位置', () {
      final order = ProxiesOrder();
      order.sort('g', [node('a', 10), node('c', 20)], ProxiesSortMode.name, hold: false);
      final next = order.sort('g', [node('c', 20), node('b', 5), node('a', 10)], ProxiesSortMode.name, hold: true);
      expect(tags(next), ['a', 'b', 'c'], reason: '按名称排序时新成员没有排在名称该在的位置');
    });

    test('保持期间新增的成员也固定位置，测完重排', () {
      final order = ProxiesOrder();
      order.sort('g', [node('a', 10), node('b', 50)], ProxiesSortMode.delay, hold: false);
      final added = order.sort(
        'g',
        [node('a', 10), node('b', 50), node('c', 20), node('d', 30)],
        ProxiesSortMode.delay,
        hold: true,
      );
      expect(tags(added), ['a', 'b', 'c', 'd'], reason: '前提：新增的成员排在最后');
      final next = [node('a', 10), node('b', 50), node('c', 90), node('d', 30)];
      expect(
        tags(order.sort('g', next, ProxiesSortMode.delay, hold: true)),
        ['a', 'b', 'c', 'd'],
        reason: '保持期间新增的成员互相换了位置',
      );
      expect(tags(order.sort('g', next, ProxiesSortMode.delay, hold: false)), ['a', 'd', 'b', 'c'], reason: '测完没有按延迟重排');
    });
  });

  group('quickPicks', () {
    ClientGroupItem group(String tag) =>
        ClientGroupItem(tag: tag, type: OutboundType.urltest, urlTestTime: 0, urlTestDelay: 0);
    bool isGroup(String type) => type == OutboundType.urltest || type == OutboundType.selector;

    test('节点多于 9 个：留下选中的那个和测得最快的 8 个；选中的在最前，其余按延迟从低到高', () {
      final items = [
        for (var i = 0; i < 12; i++) item('n$i', urlTestTime: 1, urlTestDelay: 500 - i * 10),
      ];
      final picked = quickPicks(items, selected: 'n0', isGroup: isGroup);
      expect(picked.map((i) => i.tag), ['n0', 'n11', 'n10', 'n9', 'n8', 'n7', 'n6', 'n5', 'n4']);
    });

    test('测通的不够 8 个：没测过的按订阅里的顺序补满；没测通的（测过但没有延迟）不列', () {
      final items = [
        item('a'),
        item('b', urlTestTime: 1, urlTestDelay: 0),
        item('c', urlTestTime: 1, urlTestDelay: 300),
        for (var i = 0; i < 9; i++) item('u$i'),
      ];
      final picked = quickPicks(items, selected: 'u8', isGroup: isGroup);
      expect(picked.map((i) => i.tag), ['u8', 'c', 'a', 'u0', 'u1', 'u2', 'u3', 'u4', 'u5']);
    });

    test('嵌套的代理组全部留着，在节点前面；选中的是组时节点里不占名额', () {
      final items = [
        item('n0', urlTestTime: 1, urlTestDelay: 90),
        group('auto'),
        for (var i = 1; i < 12; i++) item('n$i', urlTestTime: 1, urlTestDelay: 100 + i),
      ];
      final picked = quickPicks(items, selected: 'auto', isGroup: isGroup);
      expect(picked.map((i) => i.tag), ['auto', 'n0', 'n1', 'n2', 'n3', 'n4', 'n5', 'n6', 'n7']);
    });

    test('传入失败判定：测速失败的不列（记录被删的、旧记录还在的），选中的失败了也留着，没测过的照旧补位', () {
      final items = [
        item('sel', urlTestTime: 7, urlTestDelay: 50),
        item('ok-0', urlTestTime: 1, urlTestDelay: 100),
        item('ok-1', urlTestTime: 1, urlTestDelay: 110),
        item('ok-2', urlTestTime: 1, urlTestDelay: 120),
        for (var i = 0; i < 4; i++) item('gone-$i'),
        for (var i = 0; i < 3; i++) item('stale-$i', urlTestTime: 7, urlTestDelay: 50),
        item('untested'),
      ];
      final failed = {'sel', for (var i = 0; i < 4; i++) 'gone-$i', for (var i = 0; i < 3; i++) 'stale-$i'};
      final picked = quickPicks(items, selected: 'sel', isGroup: isGroup, failed: (n) => failed.contains(n.tag));
      expect(picked.map((i) => i.tag), ['sel', 'ok-0', 'ok-1', 'ok-2', 'untested']);
    });

    test('传入失败判定、节点不多于 9 个：全部留下，顺序不变', () {
      final items = [for (var i = 0; i < 9; i++) item('n$i', urlTestTime: 1, urlTestDelay: 900 - i)];
      expect(quickPicks(items, selected: 'n3', isGroup: isGroup, failed: (_) => true), items);
    });

    test('节点不多于 9 个：全部留下，顺序不变', () {
      final items = [for (var i = 0; i < 9; i++) item('n$i', urlTestTime: 1, urlTestDelay: 900 - i)];
      expect(quickPicks(items, selected: 'n3', isGroup: isGroup), items);
    });
  });
}
