import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

/// 从剪贴板里的文字取出订阅链接。
void main() {
  test('复制来的是「链接 + 换行 + 说明文字」：只取链接', () {
    expect(pastedLink('  https://example.com/sub?token=abc\n这是我的订阅  '), 'https://example.com/sub?token=abc');
    expect(pastedLink('https://example.com/sub 备用'), 'https://example.com/sub');
  });

  test('没有内容：空串', () {
    expect(pastedLink(null), '');
    expect(pastedLink('   \n '), '');
  });

  test('本地路径里可以有空格（Windows 盘符、UNC、file://）：整行都要，不在空格处截断', () {
    expect(pastedLink(r'C:\Users\me\My Subscriptions\proxy.yaml'), r'C:\Users\me\My Subscriptions\proxy.yaml');
    expect(pastedLink('  D:/My Files/sub.json  \n别的'), 'D:/My Files/sub.json');
    expect(pastedLink(r'\\nas\share dir\sub.yaml'), r'\\nas\share dir\sub.yaml');
    expect(pastedLink('file:///home/me/my subs/a.yaml'), 'file:///home/me/my subs/a.yaml');
  });
}
