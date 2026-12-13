import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('compareVersions', () {
    test('完全相等返回 0', () {
      expect(compareVersions('1.4.1', '1.4.1'), 0);
    });

    test('补齐缺省段后相等返回 0(1.4 与 1.4.0)', () {
      expect(compareVersions('1.4', '1.4.0'), 0);
    });

    test('末段更大返回正数', () {
      expect(compareVersions('1.4.2', '1.4.1'), greaterThan(0));
    });

    test('末段更小返回负数', () {
      expect(compareVersions('1.4.1', '1.4.2'), lessThan(0));
    });

    test('按数字而非字典序比较(1.10.0 > 1.9.0)', () {
      expect(compareVersions('1.10.0', '1.9.0'), greaterThan(0));
    });

    test('段数不等时短侧补零(1.4 < 1.4.1)', () {
      expect(compareVersions('1.4', '1.4.1'), lessThan(0));
    });

    test('容忍 v 前缀(v1.4.1 > 1.4.0)', () {
      expect(compareVersions('v1.4.1', '1.4.0'), greaterThan(0));
    });

    test('容忍大写 V 前缀', () {
      expect(compareVersions('V1.4.1', '1.4.1'), 0);
    });

    test('忽略预发布后缀(1.4.1-beta 等价 1.4.1)', () {
      expect(compareVersions('1.4.1-beta', '1.4.1'), 0);
      expect(compareVersions('1.4.1-beta', '1.4.0'), greaterThan(0));
    });

    test('忽略 build 后缀(1.4.1+73 等价 1.4.1)', () {
      expect(compareVersions('1.4.1+73', '1.4.1'), 0);
    });

    test('非数字段按 0 处理(脏输入不抛异常)', () {
      expect(compareVersions('x.y.z', '0.0.0'), 0);
      expect(compareVersions('1.x', '1.0'), 0);
    });

    test('空字符串按全 0 处理', () {
      expect(compareVersions('', '0.0.0'), 0);
    });
  });

  group('stripTagPrefix', () {
    test('去掉小写 v 前缀', () {
      expect(stripTagPrefix('v1.2.3'), '1.2.3');
    });

    test('去掉大写 V 前缀', () {
      expect(stripTagPrefix('V1.2.3'), '1.2.3');
    });

    test('无前缀时原样返回', () {
      expect(stripTagPrefix('1.2.3'), '1.2.3');
    });

    test('仅剥一个 v,不误伤 v 开头的普通段', () {
      expect(stripTagPrefix('vv1'), 'v1');
    });
  });

  group('parseTagFromReleaseRedirect', () {
    test('解析完整重定向 URL 中的 tag', () {
      expect(
        parseTagFromReleaseRedirect(
          'https://github.com/clash-sing/clash_sing_app/releases/tag/v1.4.1',
        ),
        'v1.4.1',
      );
    });

    test('解析相对路径形式的 Location', () {
      expect(parseTagFromReleaseRedirect('/releases/tag/v1.4.1'), 'v1.4.1');
    });

    test('保留 tag 中的预发布后缀', () {
      expect(
        parseTagFromReleaseRedirect(
          'https://github.com/clash-sing/clash_sing_app/releases/tag/v1.5.0-beta.1',
        ),
        'v1.5.0-beta.1',
      );
    });

    test('null 输入返回 null', () {
      expect(parseTagFromReleaseRedirect(null), isNull);
    });

    test('无关路径返回 null', () {
      expect(parseTagFromReleaseRedirect('https://github.com/x/y'), isNull);
    });
  });
}
