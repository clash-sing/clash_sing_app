import 'package:clash_sing_app/src/utils/next_node.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 「下一个节点」换到哪个节点：默认组里按订阅顺序的下一个真实节点。
void main() {
  ClientGroup group(String selected, List<(String, String)> items, {bool selectable = true}) => ClientGroup(
    tag: 'proxy',
    type: selectable ? 'selector' : 'urltest',
    selectable: selectable,
    selected: selected,
    isExpand: false,
    items: [
      for (final (tag, type) in items) ClientGroupItem(tag: tag, type: type, urlTestTime: 0, urlTestDelay: 0),
    ],
  );

  const mixed = [
    ('auto', 'urltest'),
    ('node-a', 'shadowsocks'),
    ('direct', 'direct'),
    ('node-b', 'vmess'),
    ('手动分组', 'selector'),
    ('reject', 'block'), // 安卓报的类型
    ('占位', 'reject'), // Windows 报的类型
    ('node-c', 'trojan'),
  ];

  test('换到下一个，跳过自动选择、直连、拒绝和子分组', () {
    expect(nextNodeOf(group('node-a', mixed), clashMode: 'Rule'), 'node-b');
    expect(nextNodeOf(group('node-b', mixed), clashMode: 'Global'), 'node-c');
  });

  test('到最后一个以后回到第一个', () {
    expect(nextNodeOf(group('node-c', mixed), clashMode: 'Rule'), 'node-a');
  });

  test('一直点：只在真实节点里转圈，每个都轮到', () {
    var current = 'node-a';
    final seen = <String>[];
    for (var i = 0; i < 6; i++) {
      current = nextNodeOf(group(current, mixed), clashMode: 'Rule')!;
      seen.add(current);
    }
    expect(seen, ['node-b', 'node-c', 'node-a', 'node-b', 'node-c', 'node-a']);
  });

  test('没有下一个可换：正在用自动选择、子分组、直连，或者只有一个节点', () {
    for (final selected in ['auto', '手动分组', 'direct', '']) {
      expect(nextNodeOf(group(selected, mixed), clashMode: 'Rule'), isNull, reason: '选中的是「$selected」');
    }
    expect(nextNodeOf(group('node-a', [('auto', 'urltest'), ('node-a', 'vmess')]), clashMode: 'Rule'), isNull);
  });

  test('跳过写着流量和到期的条目：它们在订阅里也是普通节点；跳过后只剩一个就没有下一个', () {
    const infos = [
      ('剩余流量：87.3 GB', 'shadowsocks'),
      ('套餐到期：长期有效', 'vmess'),
      ('EXPIRE 示例', 'trojan'),
      ('距离下次重置剩余：3 天', 'vmess'),
    ];
    final items = [...infos, ('node-a', 'vmess'), ('node-b', 'vmess')];
    expect(nextNodeOf(group('node-b', items), clashMode: 'Rule'), 'node-a');
    expect(nextNodeOf(group(infos.first.$1, items), clashMode: 'Rule'), isNull, reason: '现在选的就是说明条目');
    expect(nextNodeOf(group('node-a', [...infos, ('node-a', 'vmess')]), clashMode: 'Rule'), isNull);
  });

  test('没有下一个可换：直连模式（大小写不同也算）、默认组不能手动选、还没拿到分组', () {
    expect(nextNodeOf(group('node-a', mixed), clashMode: 'Direct'), isNull);
    expect(nextNodeOf(group('node-a', mixed), clashMode: 'direct'), isNull);
    expect(nextNodeOf(group('node-a', mixed, selectable: false), clashMode: 'Rule'), isNull);
    expect(nextNodeOf(null, clashMode: 'Rule'), isNull);
  });
}
