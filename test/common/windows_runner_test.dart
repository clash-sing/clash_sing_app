import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Windows 窗口程序（windows/runner）里关机时关系统代理的部分。
void main() {
  test('连着时关机、重启、注销：关掉 App 开的系统代理，别的代理不动', () {
    final cpp = File('windows/runner/flutter_window.cpp').readAsStringSync();
    // 取一段源码，连续空白归一成一个空格：断言不受换行和缩进影响
    String section(String pattern) =>
        (RegExp(pattern, dotAll: true).firstMatch(cpp)?.group(0) ?? '').replaceAll(RegExp(r'\s+'), ' ');

    final handler = section(r'if \(message == WM_ENDSESSION.*?\n  }');
    // wparam 为 FALSE 是会话没有结束（有程序拦下了关机）；
    // ENDSESSION_CLOSEAPP 是只关本程序（如安装程序要替换它的文件），电脑不关，内核还在运行
    expect(handler, contains('&& wparam != FALSE &&'));
    expect(handler, contains('&& (lparam & ENDSESSION_CLOSEAPP) == 0)'));
    expect(handler, contains('DisableLeftoverSystemProxy();'));

    final disable = section(r'void DisableLeftoverSystemProxy\(\) \{.*?\n\}');
    // 和 setup.iss 的同名过程认同一个样子：已开启，本机地址，例外只有 <local>；有一项不符就返回
    expect(disable, contains('L"ProxyEnable", RRF_RT_REG_DWORD, nullptr, &enabled,'));
    expect(disable, contains('|| enabled == 0) { return; }'));
    expect(disable, contains('L"ProxyServer", RRF_RT_REG_SZ, nullptr, server,'));
    expect(disable, contains('|| ::wcsncmp(server, L"127.0.0.1:", 10) != 0) { return; }'));
    expect(disable, contains('L"ProxyOverride", RRF_RT_REG_SZ, nullptr, bypass,'));
    expect(disable, contains('|| ::wcscmp(bypass, L"<local>") != 0) { return; }'));
    expect(
      section(r'kInternetSettingsKey\[\] =.*?;'),
      r'kInternetSettingsKey[] = L"Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings";',
    );
    // 只关开关，地址留着，其余由插件在下次启动时处理
    final writes = RegExp(r'RegSetKeyValueW?\([^;]*;').allMatches(disable);
    expect(writes, hasLength(1));
    expect(writes.single.group(0), contains('L"ProxyEnable", REG_DWORD, &disabled,'));
    expect(disable, contains('const DWORD disabled = 0;'));
    expect(disable, isNot(contains('RegDelete')));
    // 写完通知 WinINet
    final notify = disable.substring(disable.indexOf('RegSetKeyValue'));
    expect(notify, contains('::InternetSetOptionW(nullptr, INTERNET_OPTION_SETTINGS_CHANGED,'));
    expect(notify, contains('::InternetSetOptionW(nullptr, INTERNET_OPTION_REFRESH,'));
  });
}
