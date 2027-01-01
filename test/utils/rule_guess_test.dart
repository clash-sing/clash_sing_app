import 'package:clash_sing_app/src/utils/rule_guess.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// 输入 → 「类型=存下来的值」；认不出是 null。
void expectGuess(Map<String, String?> cases) {
  for (final MapEntry(key: text, value: expected) in cases.entries) {
    final guess = guessRule(text);
    expect(guess == null ? null : '${guess.type}=${guess.value}', expected, reason: '输入「$text」');
  }
}

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('域名：按后缀匹配，子域名一起算', () {
    expectGuess({
      'example.com': 'domain_suffix=example.com',
      'www.example.com': 'domain_suffix=www.example.com',
      ' Example.com ': 'domain_suffix=example.com',
      'cn': 'domain_keyword=cn',
    });
  });

  test('别的写法也是域名：通配、网址、带端口', () {
    expectGuess({
      '*.example.com': 'domain_suffix=example.com',
      '+.example.com': 'domain_suffix=example.com',
      '.example.com': 'domain_suffix=example.com',
      '.cn': 'domain_suffix=cn',
      'https://www.example.com/a?b=c': 'domain_suffix=www.example.com',
      'example.com/path': 'domain_suffix=example.com',
      'example.com:443': 'domain_suffix=example.com',
      // 日志和 DNS 工具里的域名末尾带点
      'www.example.com.': 'domain_suffix=www.example.com',
      'https://www.example.com./a': 'domain_suffix=www.example.com',
      'http://192.0.2.1:8080/': 'ip_cidr=192.0.2.1',
    });
  });

  test('IP 和网段；写到一半的认不出，不当成域名关键字', () {
    expectGuess({
      '192.0.2.1': 'ip_cidr=192.0.2.1',
      '10.0.0.0/8': 'ip_cidr=10.0.0.0/8',
      '10.0.': null,
      '10.0.0.0/99': null,
      '300.1.1.1': null,
      // 一次只填一个：填了几个时不能只存下第一个
      '10.0.0.0/8,192.168.0.0/16': null,
      '10.0.0.0/8 192.168.0.0/16': null,
      '10.0.0.0/8、192.168.0.0/16': null,
      // 从配置里连着后面的内容一起复制：不能丢掉掩码
      '10.0.0.0/8,no-resolve': null,
      '10.0.0.0/8 DIRECT': null,
      '192.0.2.1/login': 'ip_cidr=192.0.2.1',
    });
  });

  test('端口和端口范围', () {
    expectGuess({
      '443': 'port=443',
      '1000:2000': 'port_range=1000:2000',
      '70000': null,
      // 超出 65535 的端口会让内核拒收整份配置
      '1000:99999': null,
      '70000-80000': null,
    });
  });

  test('连字符写的端口范围：存成冒号；只有数字和分隔符的内容不当成域名关键字', () {
    expectGuess({
      '1000-2000': 'port_range=1000:2000',
      '192.0.2.1-192.0.2.9': null,
      '1000:2000': 'port_range=1000:2000',
      'ad-service': 'domain_keyword=ad-service',
      'my-site.com': 'domain_suffix=my-site.com',
    });
  });

  test('IPv4 地址带端口：只取地址，和写成网址时一样', () {
    expectGuess({
      '192.0.2.1:8080': 'ip_cidr=192.0.2.1',
      'http://192.0.2.1:8080/': 'ip_cidr=192.0.2.1',
      '300.1.1.1:80': null,
      '10.0.0.0/99': null,
    });
  });

  test('一个词：域名关键字；空的、带空格的、正则认不出', () {
    expectGuess({
      'example': 'domain_keyword=example',
      'example.': 'domain_keyword=example.',
      'ad-service': 'domain_keyword=ad-service',
      '': null,
      '  ': null,
      'two words': null,
      r'^stun\..+': null,
    });
  });

  test('手机上：com.、org.、net. 开头的是包名，公共后缀仍是域名', () {
    expectGuess({
      'com.android.vending': 'package_name=com.android.vending',
      'org.example.messenger': 'package_name=org.example.messenger',
      'com.example_app.video': 'package_name=com.example_app.video',
      'com.cn': 'domain_suffix=com.cn',
      'net.example.edu.cn': 'domain_suffix=net.example.edu.cn',
      // 别的后缀开头：至少三段，最后一段不是域名后缀
      'tv.example.player': 'package_name=tv.example.player',
      'ai.example.player': 'package_name=ai.example.player',
      'ai.example.com': 'domain_suffix=ai.example.com',
      'cn.example.office_eng': 'package_name=cn.example.office_eng',
      'cn.example': 'domain_suffix=cn.example',
      'cn.example.com': 'domain_suffix=cn.example.com',
      'api.example.player': 'domain_suffix=api.example.player',
      'us.example.meetings': 'package_name=us.example.meetings',
      'us.example.com': 'domain_suffix=us.example.com',
      // 中间或末尾有 android 一段的是包名，以域名后缀结尾的除外
      'example.android.view': 'package_name=example.android.view',
      'air.tv.example.android': 'package_name=air.tv.example.android',
      'tv.example.android.app': 'package_name=tv.example.android.app',
      'tv.example.app': 'domain_suffix=tv.example.app',
      'developer.android.com': 'domain_suffix=developer.android.com',
      'developer.android.example.cn': 'domain_suffix=developer.android.example.cn',
      'tv.example.com': 'domain_suffix=tv.example.com',
      '/usr/bin/example': null,
      'example.exe': 'domain_suffix=example.exe',
    });
  });

  test('Windows：.exe 是进程名，盘符和网络共享开头的是进程路径，引号去掉；没有包名', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expectGuess({
      'chrome.exe': 'process_name=chrome.exe',
      'My App.EXE': 'process_name=My App.EXE',
      r'"C:\Program Files\Example\example.exe"': r'process_path=C:\Program Files\Example\example.exe',
      r'\\server\share\example.exe': r'process_path=\\server\share\example.exe',
      'com.android.vending': 'domain_suffix=com.android.vending',
      'example.com': 'domain_suffix=example.com',
    });
  });

  test('Linux：斜杠开头的是进程路径，终端的转义去掉', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expectGuess({
      r'/Applications/Example\ App.app/Contents/MacOS/Example\ App':
          'process_path=/Applications/Example App.app/Contents/MacOS/Example App',
      'example.com/path': 'domain_suffix=example.com',
    });
  });

  test('macOS：沙盒不支持按进程匹配，路径不误判为进程规则，包名不误判为 Android 包名', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expectGuess({
      r'/Applications/Example\ App.app/Contents/MacOS/Example\ App': null,
      '/usr/bin/curl': null,
      'com.android.vending': 'domain_suffix=com.android.vending',
      'example.com/path': 'domain_suffix=example.com',
    });
  });
}
