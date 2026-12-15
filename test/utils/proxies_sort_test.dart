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
  });
}
