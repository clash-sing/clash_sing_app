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
}
