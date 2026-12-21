import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:flutter_test/flutter_test.dart';

/// 长节点名怎么拆成主行和副行。
void main() {
  test('按「|」拆：第一段是主行，其余用「·」连成副行', () {
    final n = splitNodeName('🇺🇸 美国 洛杉矶 05 | IEPL 专线 | 流媒体解锁 | 2x 倍率');
    expect(n.primary, '🇺🇸 美国 洛杉矶 05');
    expect(n.secondary, 'IEPL 专线 · 流媒体解锁 · 2x 倍率');
  });

  test('没有「|」的名字整串当主行，没有副行', () {
    final n = splitNodeName('🇭🇰 Hong Kong Premium Anycast BGP Datacenter Node 12');
    expect(n.primary, '🇭🇰 Hong Kong Premium Anycast BGP Datacenter Node 12');
    expect(n.secondary, isNull);
  });

  test('空的段落丢掉；第一段是空的时候不拆', () {
    expect(splitNodeName('日本 03 |  | 解锁').secondary, '解锁');
    expect(splitNodeName('日本 03 | ').secondary, isNull);
    final n = splitNodeName(' | 只有后半段');
    expect(n.primary, '| 只有后半段');
    expect(n.secondary, isNull);
  });

  test('主行重名：只差后半截的名字算重名；主行不同、或者只有它自己时不算', () {
    const names = ['香港 | IEPL', '香港 | 流媒体', '日本 01 | IEPL', '日本 02'];
    expect(sharesPrimaryName(names, '香港 | IEPL'), isTrue);
    expect(sharesPrimaryName(names, '香港 | 流媒体'), isTrue);
    expect(sharesPrimaryName(names, '日本 01 | IEPL'), isFalse);
    expect(sharesPrimaryName(names, '日本 02'), isFalse);
    expect(sharesPrimaryName(const ['香港 | IEPL'], '香港 | IEPL'), isFalse);
  });

  test('名字开头的国旗单独拿出来：只认开头的一面，去掉以后没有字的不拆', () {
    expect(splitFlag('🇺🇸 美国 洛杉矶 05'), ('🇺🇸', '美国 洛杉矶 05'));
    expect(splitFlag('🇯🇵日本 01'), ('🇯🇵', '日本 01'));
    expect(splitFlag('日本 🇯🇵 01'), (null, '日本 🇯🇵 01'));
    expect(splitFlag('🚀 自动选择'), (null, '🚀 自动选择'));
    expect(splitFlag('🇺🇸'), (null, '🇺🇸'));
    expect(splitFlag('node-a'), (null, 'node-a'));
  });
}
