import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 两个区域指示符拼成一面旗：T + W
  const tw = '\u{1F1F9}\u{1F1FC}';
  const jp = '\u{1F1EF}\u{1F1F5}';

  test('显示节点名时不画这面旗：旗和它后面的空白一起去掉，别的字不动', () {
    expect(displayNodeName('$tw 台湾 07'), '台湾 07');
    expect(displayNodeName('${tw}7台湾-示例线路'), '7台湾-示例线路');
    expect(displayNodeName('台湾 $tw 07'), '台湾 07');
    expect(displayNodeName('台湾 07'), '台湾 07');
  });

  test('别的旗照常显示', () {
    expect(displayNodeName('$jp 日本 03'), '$jp 日本 03');
    // 相邻的区域指示符按两个一对来认：JP 后面跟 TW，只去掉后面那一面
    expect(displayNodeName('$jp$tw'), jp);
    // 不成对的不误伤：W 前面的 T 属于前一面旗（这里是 🇦🇹 + 🇼🇸，没有 TW）
    const at = '\u{1F1E6}\u{1F1F9}';
    const ws = '\u{1F1FC}\u{1F1F8}';
    expect(displayNodeName('$at$ws'), '$at$ws');
  });

  test('拆成主行副行、读给读屏的名字，都用处理过的名字', () {
    expect(splitNodeName('$tw 台湾 07 | IEPL').primary, '台湾 07');
    expect(splitNodeName('$tw 台湾 07 | IEPL').secondary, 'IEPL');
    expect(spokenNodeName('$tw 台湾 07 | IEPL'), '台湾 07，IEPL');
  });
}
