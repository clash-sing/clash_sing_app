import 'dart:io';

import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:flutter_test/flutter_test.dart';

/// Windows 窗口程序（windows/runner）里 Dart 测试跑不到的部分，对着源码核对。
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

  test('系统和浏览器提示里写的程序名是 Clash Sing；定数据目录的两项不变', () {
    final rc = File('windows/runner/Runner.rc').readAsStringSync();
    String? value(String key) => RegExp('VALUE "$key", "([^"]*)"').firstMatch(rc)?.group(1);
    expect(value('FileDescription'), 'Clash Sing');
    // path_provider 用这两项拼数据目录：改了的话，更新后订阅和设置就找不到了
    expect(value('CompanyName'), 'com.clashsing');
    expect(value('ProductName'), 'clash_sing_app');
  });

  test('界面用 Skia 画：在创建窗口之前关掉 Impeller', () {
    final cpp = File('windows/runner/main.cpp').readAsStringSync();
    final off = cpp.indexOf('project.set_impeller_switch(flutter::ImpellerSwitch::Disabled);');
    expect(off, greaterThan(cpp.indexOf('flutter::DartProject project(')));
    expect(off, lessThan(cpp.indexOf('FlutterWindow window(project')));
  });

  test('窗口收在托盘里时引擎停止出帧，不管怎样显示出来都恢复', () {
    final cpp = File('windows/runner/flutter_window.cpp').readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
    String section(String pattern) => RegExp(pattern).firstMatch(cpp)?.group(0) ?? '';
    // 引擎把外层窗口和子窗口分开记，两个都看不见才停
    final sync = section(r'void FlutterWindow::SyncVisibility\(\) \{.*?\} \}');
    expect(sync, contains('const bool visible = ::IsWindowVisible(GetHandle()) && !::IsIconic(GetHandle());'));
    expect(sync, contains('for (HWND window : {GetHandle(), flutter_controller_->view()->GetNativeWindow()}) {'));
    expect(sync, contains('ProcessExternalWindowMessage( window, WM_SHOWWINDOW, visible, 0);'));
    // 显示、隐藏、改尺寸都有这条消息。引擎收到 WM_SIZE 就算看得见，所以等基类处理完（它发出 WM_SIZE）再告诉引擎
    final changed = section(r'case WM_WINDOWPOSCHANGED: \{.*?return result; \}');
    expect(changed, contains('Win32Window::MessageHandler(hwnd, message, wparam, lparam);'));
    expect(changed, contains('if (first_frame_shown_ && flutter_controller_) SyncVisibility();'));
    expect(changed.indexOf('Win32Window::MessageHandler'), lessThan(changed.indexOf('SyncVisibility')));
    // 开机自启时窗口一直没有显示，第一帧以后告诉一次。更早告诉的话第一帧就画不出来
    final firstFrame = section(r'SetNextFrameCallback\(.*?\}\);');
    expect(firstFrame, contains('first_frame_shown_ = true;'));
    expect(firstFrame, endsWith('SyncVisibility(); });'));
  });

  test('锁屏、管理员确认窗口关掉以后重画一帧，不改引擎记的窗口状态', () {
    final cpp = File('windows/runner/flutter_window.cpp').readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
    // 盖着时画的最后一帧不会显示出来；之后内容没再变的话，画面停在旧的样子
    expect(cpp, contains('::SetWinEventHook( EVENT_SYSTEM_DESKTOPSWITCH, EVENT_SYSTEM_DESKTOPSWITCH, nullptr,'));
    expect(cpp, contains('::UnhookWinEvent(desktop_hook_);'));
    // 当成隐藏再显示的话，回来时输入框里的字会被全选，接着打字就覆盖掉
    expect(cpp, contains('case kDesktopSwitched: if (flutter_controller_) flutter_controller_->ForceRedraw(); return 0;'));
  });

  test('第一帧以后窗口由 Dart 显示（可能要最大化），窗口程序等 1 秒还没显示才兜底', () {
    final cpp = File('windows/runner/flutter_window.cpp').readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
    // 马上显示的话，和 Dart 抢先后：先按普通尺寸显示再最大化，会闪一下黑边
    final firstFrame = RegExp(r'SetNextFrameCallback\(.*?\}\);').firstMatch(cpp)?.group(0) ?? '';
    expect(firstFrame, contains('if (!start_hidden) ::SetTimer(GetHandle(), kShowFallbackTimer, 1000, nullptr);'));
    expect(firstFrame, isNot(contains('Show();')));
    // 显示过一次就取消，之后收进托盘不会被它再弹出来
    expect(cpp, contains('if (visible) ::KillTimer(GetHandle(), kShowFallbackTimer);'));
    expect(
      cpp,
      contains('case WM_TIMER: if (wparam != kShowFallbackTimer) break; ::KillTimer(hwnd, kShowFallbackTimer); Show(); return 0;'),
    );
  });

  test('窗口还没显示时改尺寸，攒到一起再改子窗口；已经显示的（最大化启动）马上改，不然会闪黑边', () {
    final cpp = File('windows/runner/flutter_window.cpp').readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
    expect(
      cpp,
      contains(
        'case WM_SIZE: if (!first_frame_shown_ && !::IsWindowVisible(hwnd)) { ::PostMessage(hwnd, kResizeContent, 0, 0); return 0; } break; '
        'case kResizeContent: return Win32Window::MessageHandler(hwnd, WM_SIZE, 0, 0);',
      ),
    );
    final firstFrame = RegExp(r'SetNextFrameCallback\(.*?\}\);').firstMatch(cpp)?.group(0) ?? '';
    expect(firstFrame, contains('first_frame_shown_ = true;'));
  });

  test('最大化时屏幕缩放变了（换到另一块屏、改缩放比例），内容马上跟着变', () {
    final cpp = File('windows/runner/flutter_window.cpp').readAsStringSync().replaceAll(RegExp(r'\s+'), ' ');
    final changed = RegExp(r'case WM_DPICHANGED: \{.*?return result; \}').firstMatch(cpp)?.group(0) ?? '';
    // 窗口的位置和大小仍按系统建议的调整
    expect(changed, contains('Win32Window::MessageHandler(hwnd, message, wparam, lparam);'));
    // 引擎收到新缩放只记下来，下一次收到尺寸才告诉界面；最大化时尺寸先变、缩放后到，所以再发一次尺寸
    final resend = changed.indexOf('::SendMessage(view, WM_SIZE, SIZE_RESTORED, MAKELPARAM(size.right, size.bottom));');
    expect(resend, greaterThan(changed.indexOf('Win32Window::MessageHandler')));
    // 引擎收到尺寸就当成看得见：收在托盘里时要再告诉它看不见
    expect(changed.indexOf('if (first_frame_shown_) SyncVisibility();'), greaterThan(resend));
  });

  test('「代理已断开」通知：两边的通道同名；卸载时清掉的正是登记的那个名字', () {
    final window = File('windows/runner/flutter_window.cpp').readAsStringSync();
    expect(window, contains('kStoppedNoticeChannel[] = "$stoppedNoticeChannel"'));
    final notice = File('windows/runner/stopped_notice.cpp').readAsStringSync();
    final id = RegExp(r'kAppId\[\] = L"([^"]+)"').firstMatch(notice)!.group(1)!;
    final setup = File('setup.iss').readAsStringSync();
    expect(setup, contains("RegDeleteKeyIncludingSubkeys(HKCU, 'Software\\Classes\\AppUserModelId\\$id');"));
    expect(setup, contains("Notifications\\Settings\\$id');"));
    expect(setup.substring(setup.indexOf('procedure CurUninstallStepChanged')), contains('  RemoveNoticeRegistration();'));
    // 通知上的图标
    expect(notice, contains(r'data\\flutter_assets\\assets\\desktop\\logo.ico'));
    expect(File('assets/desktop/logo.ico').existsSync(), isTrue);
  });
}
