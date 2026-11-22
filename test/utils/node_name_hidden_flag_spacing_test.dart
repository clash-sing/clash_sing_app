import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 两个区域指示符拼成一面旗：T + W（显示时不画的那一面）
  const flag = '\u{1F1F9}\u{1F1FC}';

  test('旗夹在两个词之间、旗前没有空白：旗后的空白留着，两个词不并成一个', () {
    expect(displayNodeName('node-$flag a'), 'node- a', reason: '旗后的空白被吞掉，两个词并在了一起');
    expect(displayNodeName('nodeA$flag b'), 'nodeA b', reason: '旗后的空白被吞掉，两个词并在了一起');
    expect(splitNodeName('nodeA$flag b | relay').primary, 'nodeA b', reason: '主行里两个词并在了一起');
    expect(spokenNodeName('nodeA$flag b | relay'), 'nodeA b，relay', reason: '读屏名里两个词并在了一起');
  });

  test('旗在最前、后面跟分隔符：主行取第一个非空的段，不以分隔符开头', () {
    final spaced = splitNodeName('$flag | node-a');
    expect(spaced.primary, 'node-a', reason: '主行以分隔符开头');
    expect(spaced.secondary, isNull);

    final tight = splitNodeName('$flag| node-a | relay');
    expect(tight.primary, 'node-a', reason: '主行以分隔符开头');
    expect(tight.secondary, 'relay');

    expect(spokenNodeName('$flag | node-a'), 'node-a');
    expect(spokenNodeName('$flag| node-a | relay'), 'node-a，relay');
  });

  test('旗的位置、旗前旗后有没有空白，各种组合', () {
    // 最前（旗前没有字符）
    expect(displayNodeName('$flag node-a'), 'node-a');
    expect(displayNodeName('${flag}node-a'), 'node-a');
    // 中间
    expect(displayNodeName('a $flag b'), 'a b');
    expect(displayNodeName('a ${flag}b'), 'a b');
    expect(displayNodeName('a$flag b'), 'a b');
    expect(displayNodeName('a${flag}b'), 'ab');
    // 最后
    expect(displayNodeName('node-a $flag'), 'node-a');
    expect(displayNodeName('node-a$flag'), 'node-a');
    expect(displayNodeName('node-a $flag '), 'node-a');
    expect(displayNodeName('node-a$flag '), 'node-a');
  });
}
