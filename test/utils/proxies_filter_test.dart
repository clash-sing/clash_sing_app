import 'package:clash_sing_app/src/utils/proxies_sort.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 节点页的搜索：按名字筛，不分大小写；顺序不变。
void main() {
  ClientGroupItem item(String tag) =>
      ClientGroupItem(tag: tag, type: OutboundType.socks, urlTestTime: 0, urlTestDelay: 0);
  final items = [item('🇭🇰 Hong Kong 01'), item('🇯🇵 Tokyo | IEPL'), item('香港 02'), item('auto')];
  List<String> tags(String q) => filterGroupItems(items, q).map((i) => i.tag).toList();

  test('空的、只有空白的搜索词：全部留下', () {
    expect(tags(''), hasLength(4));
    expect(tags('   '), hasLength(4));
  });

  test('不分大小写，名字里任何位置都算', () {
    expect(tags('hong'), ['🇭🇰 Hong Kong 01']);
    expect(tags('IEPL'), ['🇯🇵 Tokyo | IEPL']);
    expect(tags('iepl'), ['🇯🇵 Tokyo | IEPL']);
    expect(tags('0'), ['🇭🇰 Hong Kong 01', '香港 02']);
  });

  test('中文照字面找；前后的空白不算', () {
    expect(tags(' 香港 '), ['香港 02']);
  });

  test('几个词用空格隔开：都要有', () {
    expect(tags('kong 01'), ['🇭🇰 Hong Kong 01']);
    expect(tags('kong 02'), isEmpty);
  });

  test('没有匹配的：空列表；原列表不动', () {
    expect(tags('nothing'), isEmpty);
    expect(items, hasLength(4));
  });
}
