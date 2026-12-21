import 'dart:io';

import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';

/// 字阶（`AppType.s10 … s16`）。
final scale = <double>{10, 11, 12, 13, 14, 16};

/// 字阶以外、有意保留的字号：写明用在哪里。
final display = <double, String>{
  24: '页面标题（`PageTitle`，没有返回键时）；鼠标操作的平台上主页已连接时的节点名',
  19: '页面标题（`PageTitle`，带返回键时）',
  20: '页面标题（`PageTitle`，鼠标操作的平台上，没有返回键时）',
  44: '鼠标操作的平台上主页节点名前面的国旗（是图，不是字）',
  17: '节点列表里单独一格的国旗（是图，不是字）',
};

/// 找出一段源码里写成数字、又不在字阶和白名单里的字号，返回「行号: 表达式」。
///
/// 看的是 `fontSize:` 后面的整个表达式（到这个参数结束为止，可以跨行），里面出现的每个
/// 数字都要在字阶里：`cond ? 12.5 : 15` 两个都查。注释里的不算。乘号后面的数字是比例
/// （`size * 0.8`），不算字号。
///
/// 查不到的：字号先存进变量或常量再用（`fontSize: size`）。大数字读数（`readouts.dart`
/// 的 `size`、`numSize`、`wordSize`，20 到 44）就是这样传进来的，不在字阶里，也不归这条
/// 测试管。
List<String> offScale(String source, {Set<double>? seen}) {
  // 行注释去掉（`://` 是网址，不是注释），换成等长的空白，行号不变
  final code = source.replaceAllMapped(RegExp(r'(?<!:)//[^\n]*'), (m) => ' ' * m.group(0)!.length);
  final found = <String>[];
  for (final m in RegExp(r'\bfontSize:').allMatches(code)) {
    // 表达式到同一层的逗号、右括号或分号为止
    var depth = 0;
    var end = m.end;
    for (; end < code.length; end++) {
      final c = code[end];
      if (c == '(' || c == '[' || c == '{') depth++;
      if (c == ')' || c == ']' || c == '}') {
        if (depth == 0) break;
        depth--;
      }
      if ((c == ',' || c == ';') && depth == 0) break;
    }
    final expr = code.substring(m.end, end);
    for (final n in RegExp(r'(?<![\w.])\d+(?:\.\d+)?(?![\w.])').allMatches(expr)) {
      // 乘号后面的是比例
      if (RegExp(r'[*/]\s*$').hasMatch(expr.substring(0, n.start))) continue;
      final value = double.parse(n.group(0)!);
      seen?.add(value);
      if (!scale.contains(value) && !display.containsKey(value)) {
        final line = '\n'.allMatches(code.substring(0, m.start)).length + 1;
        found.add('$line: fontSize:${expr.replaceAll(RegExp(r'\s+'), ' ')}');
      }
    }
  }
  return found;
}

/// 手机端的字号只用字阶里的这几档。新写的界面想用别的字号，先想想是不是该并进现有的一档；
/// 真要加一档，改这里的白名单。
void main() {
  test('字阶常量就是这六档', () {
    expect({AppType.s10, AppType.s11, AppType.s12, AppType.s13, AppType.s14, AppType.s16}, scale);
  });

  group('扫描本身', () {
    test('字阶外的数字：拦住', () {
      expect(offScale('TextStyle(fontSize: 12.5)'), hasLength(1));
      expect(offScale('TextStyle(fontSize: 15.0, color: c)'), hasLength(1));
    });
    test('条件表达式里的每个数字都查', () {
      expect(offScale('TextStyle(fontSize: c ? 12.5 : 15)'), hasLength(2));
      expect(offScale('TextStyle(fontSize: c ? 13 : 12.5)'), hasLength(1));
    });
    test('数字写在下一行：拦住，行号是 fontSize 那一行', () {
      expect(offScale('a\nTextStyle(\n  fontSize:\n      12.5,\n)'), ['3: fontSize: 12.5']);
    });
    test('注释里的不算（整行注释、行尾注释）', () {
      expect(offScale('// fontSize: 12.5\nTextStyle(fontSize: 13) // 原来是 fontSize: 12.5'), isEmpty);
    });
    test('字阶里的数字、字阶常量、变量、比例：放过', () {
      expect(offScale('TextStyle(fontSize: 13)'), isEmpty);
      expect(offScale('TextStyle(fontSize: AppType.s13)'), isEmpty);
      expect(offScale('TextStyle(fontSize: size * 0.8)'), isEmpty);
      expect(offScale('TextStyle(fontSize: f(x, 3))'), hasLength(1), reason: '括号里的数字也查');
    });
    test('白名单里的大字号：放过', () {
      expect(offScale('TextStyle(fontSize: leading == null ? 24 : 19)'), isEmpty);
    });
  });

  test('手机端源码里写成数字的 fontSize 都在字阶或白名单里', () {
    final files = [
      for (final f in Directory('lib/src/ui').listSync(recursive: true))
        // Windows 上路径分隔符是反斜杠：先统一成正斜杠再判断
        if (f is File && f.path.endsWith('.dart') && f.path.replaceAll('\\', '/').contains('/mobile/')) f,
    ];
    expect(files.length, greaterThan(10), reason: '没有扫到手机端的源码文件（要从仓库根目录运行）');
    final found = <String>[];
    final seen = <double>{};
    for (final file in files) {
      for (final hit in offScale(file.readAsStringSync(), seen: seen)) {
        found.add('${file.path.replaceAll('\\', '/')}:$hit');
      }
    }
    expect(found, isEmpty, reason: '这些字号不在字阶里：\n${found.join('\n')}');
    // 白名单里的例外要真的还在用：过期了就删掉
    for (final value in display.keys) {
      expect(seen, contains(value), reason: '白名单里的 $value 已经没有地方用，删掉它');
    }
  });
}
