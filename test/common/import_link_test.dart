import 'package:clash_sing_app/src/common/import_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseImportLink：面板「一键导入」发来的链接', () {
    test('clash://install-config 取出订阅链接', () {
      final link = parseImportLink('clash://install-config?url=https%3A%2F%2Fexample.com%2Fsub%3Ftoken%3Dabc');
      expect(link?.url, 'https://example.com/sub?token=abc');
      expect(link?.name, isNull);
    });

    test('clash://install-config 带 name 时一起取出', () {
      final link = parseImportLink(
        'clash://install-config?url=https%3A%2F%2Fexample.com%2Fsub&name=%E7%A4%BA%E4%BE%8B%E8%AE%A2%E9%98%85',
      );
      expect(link?.url, 'https://example.com/sub');
      expect(link?.name, '示例订阅');
    });

    test('url 没做百分号编码时按标准查询串解析：& 后面算下一个参数，+ 是空格（面板要先编码）', () {
      final link = parseImportLink('clash://install-config?url=https://example.com/sub?token=a+b&flag=meta&name=X');
      expect(link?.url, 'https://example.com/sub?token=a b');
      expect(link?.name, 'X');
    });

    test('clashmeta://install-config 与 clash:// 同样处理', () {
      final link = parseImportLink('clashmeta://install-config?url=https%3A%2F%2Fexample.com%2Fsub');
      expect(link?.url, 'https://example.com/sub');
    });

    test('sing-box://import-remote-profile 的名字在 # 后面', () {
      final link = parseImportLink(
        'sing-box://import-remote-profile?url=https%3A%2F%2Fexample.com%2Fsub#%E7%A4%BA%E4%BE%8B%E8%AE%A2%E9%98%85',
      );
      expect(link?.url, 'https://example.com/sub');
      expect(link?.name, '示例订阅');
    });

    test('scheme 和动作不分大小写', () {
      final link = parseImportLink('CLASH://Install-Config?url=https%3A%2F%2Fexample.com%2Fsub');
      expect(link?.url, 'https://example.com/sub');
    });

    test('订阅链接只收 http 与 https', () {
      expect(parseImportLink('clash://install-config?url=http%3A%2F%2Fexample.com%2Fsub')?.url, 'http://example.com/sub');
      expect(parseImportLink('clash://install-config?url=file%3A%2F%2F%2Fdata%2Fx.yaml'), isNull);
      expect(parseImportLink('clash://install-config?url=javascript%3Aalert(1)'), isNull);
      expect(parseImportLink('clash://install-config?url=example.com%2Fsub'), isNull);
    });

    test('订阅链接两头的空白去掉；空的名字当作没有', () {
      final link = parseImportLink('clash://install-config?url=%20https%3A%2F%2Fexample.com%2Fsub%20&name=%20');
      expect(link?.url, 'https://example.com/sub');
      expect(link?.name, isNull);
    });

    test('# 后面的名字解不出来（不是合法的 UTF-8）：名字当作没有，订阅链接照常取出', () {
      final link = parseImportLink('sing-box://import-remote-profile?url=https%3A%2F%2Fexample.com%2Fsub#%FF');
      expect(link?.url, 'https://example.com/sub');
      expect(link?.name, isNull);
    });

    test('name 解不出来（不是合法的 UTF-8）：名字当作没有，订阅链接照常取出', () {
      final link = parseImportLink('clash://install-config?url=https%3A%2F%2Fexample.com%2Fsub&name=%FF');
      expect(link?.url, 'https://example.com/sub');
      expect(link?.name, isNull);
    });

    test('和标准的 query 解码一致：+ 是空格，同名参数取最后一个', () {
      final link = parseImportLink('clash://install-config?url=https%3A%2F%2Fexample.com%2Fold&url=https%3A%2F%2Fexample.com%2Fsub&name=a+b');
      expect(link?.url, 'https://example.com/sub');
      expect(link?.name, 'a b');
    });

    test('名字里的换行和其他控制字符换成空格：名称框是单行的', () {
      final link = parseImportLink('clash://install-config?url=https%3A%2F%2Fexample.com%2Fsub&name=A%0AB%0D%0A%09C%00');
      expect(link?.name, 'A B C');
      expect(parseImportLink('sing-box://import-remote-profile?url=https%3A%2F%2Fexample.com%2Fsub#A%0AB')?.name, 'A B');
      for (final separator in ['%C2%85', '%E2%80%A8', '%E2%80%A9']) {
        expect(parseImportLink('clash://install-config?url=https%3A%2F%2Fexample.com%2Fsub&name=A${separator}B')?.name, 'A B', reason: separator);
      }
    });

    test('同名参数最后一个解不出来：不退回前一个值', () {
      expect(parseImportLink('clash://install-config?url=https%3A%2F%2Fexample.com%2Fsub&url=%FF'), isNull);
      final link = parseImportLink('clash://install-config?url=https%3A%2F%2Fexample.com%2Fsub&name=old&name=%FF');
      expect(link?.url, 'https://example.com/sub');
      expect(link?.name, isNull);
    });

    test('订阅链接里有控制字符（解码后有换行等）：不导入', () {
      for (final bad in ['%0A', '%0D', '%00', '%09', '%7F', '%C2%85', '%E2%80%A8']) {
        expect(parseImportLink('clash://install-config?url=https%3A%2F%2Fexample.com%2Fx${bad}y'), isNull, reason: bad);
      }
      expect(parseImportLink('clash://install-config?url=https%3A%2F%2Fexample.com%00%2Fsub'), isNull);
      // 在首尾的也算：不能先去掉首尾空白再检查
      expect(parseImportLink('clash://install-config?url=%0Ahttps%3A%2F%2Fexample.com%2Fsub'), isNull);
      expect(parseImportLink('clash://install-config?url=https%3A%2F%2Fexample.com%2Fsub%09'), isNull);
    });

    test('认不出来的一律不导入', () {
      expect(parseImportLink('clash://install-config?url=%FF'), isNull);
      expect(parseImportLink(null), isNull);
      expect(parseImportLink(''), isNull);
      expect(parseImportLink('clash://install-config'), isNull);
      expect(parseImportLink('clash://install-config?url='), isNull);
      expect(parseImportLink('clash://other?url=https%3A%2F%2Fexample.com%2Fsub'), isNull);
      expect(parseImportLink('sing-box://install-config?url=https%3A%2F%2Fexample.com%2Fsub'), isNull);
      expect(parseImportLink('hiddify://import/https%3A%2F%2Fexample.com%2Fsub'), isNull);
      expect(parseImportLink('https://example.com/sub'), isNull);
      expect(parseImportLink('not a link %%'), isNull);
    });
  });
}
