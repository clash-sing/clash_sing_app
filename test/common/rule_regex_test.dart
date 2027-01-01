import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:flutter_test/flutter_test.dart';

/// 域名正则：内核编译不了的写法在输入时就挡住，不等到连接失败才知道。
/// 两组都用随包的内核核对过。
void main() {
  final rule = RuleRegistry.rules[RuleRegistry.domainRegex]!;

  test('内核不支持的写法：不收', () {
    for (final value in [
      r'(?=a)b', r'^(?!www\.)example\.com$', r'(?<=a)b', r'(?<!a)b', r'(?>a)b', r'(?#x)a',
      r'(a)\1', r'(?<n>a)\k<n>', r'\u0041', r'\Z', '[a-', '(',
      r'[\u4e00-\u9fa5]+\.com', r'[^\u0041]',
      r'[\x{4e00}-\x{9fa5}', r'^[\x{4e00}-\x{9fa5}]+(\.com$',
      r'[z-\x{61}]', r'[\x{9fa5}-\x{4e00}]',
    ]) {
      expect(rule.accepts(value), isFalse, reason: value);
    }
  });

  test('内核支持的写法：照收', () {
    for (final value in [
      r'^(www\.)?example\.com$', r'(?i)example', r'(?P<n>a)', r'(?<n>a)', r'(?:a|b)', r'(?s-i:a)',
      r'\d+\.com', r'\p{Han}', r'\x41', r'\(?=a', r'[(?=]a', r'\/a\-b\_c', r'\\1', r'[\d\-]+\.com', r'[\x{4e00}-\x{9fa5}]+', r'[\\u]',
      r'^[\x{4e00}-\x{9fa5}]+\.com$', r'\\x{4e00}', r'(?i)[\x{4e00}-\x{9fa5}]+',
      // 一头写成码点、另一头直接写字的范围
      r'[\x{61}-z]+\.com', r'^[가-\x{D7A3}]+\.kr$', r'[丁-\x{9fa5}]+', r'[a-\x{1F600}]',
    ]) {
      expect(rule.accepts(value), isTrue, reason: value);
    }
  });
}
