import 'dart:io';

import 'package:clash_sing_app/src/desktop/windows_installer.dart';
import 'package:flutter_test/flutter_test.dart';

/// 安装脚本 setup.iss 里一键导入的协议注册：和 Android 认的是同一组 scheme（`import_link.dart`）。
void main() {
  const schemes = ['clash', 'clashmeta', 'sing-box'];

  late String iss;
  late List<String> registry;

  setUpAll(() {
    iss = File('setup.iss').readAsStringSync();
    final section = RegExp(r'^\[Registry\]\s*$(.*?)(?=^\[)', multiLine: true, dotAll: true).firstMatch(iss);
    expect(section, isNotNull, reason: 'setup.iss 里要有 [Registry] 段');
    registry = section!.group(1)!.split('\n').map((l) => l.trim()).where((l) => l.startsWith('Root:')).toList();
  });

  String? entry(String subkey, String valueName) {
    for (final l in registry) {
      if (l.contains('Subkey: "$subkey";') && l.contains('ValueName: "$valueName";')) return l;
    }
    return null;
  }

  String? section(String name) =>
      RegExp('^\\[$name\\]\\s*\$(.*?)(?=^\\[)', multiLine: true, dotAll: true).firstMatch(iss)?.group(1);

  test('Windows 10 以前的系统、32 位系统：安装程序不往下装，说明需要什么系统', () {
    // 不写时安装程序放行到 Windows 7，装完打不开
    expect(section('Setup'), contains(RegExp(r'^MinVersion=10\.0$', multiLine: true)));
    expect(section('Setup'), contains(RegExp(r'^ArchitecturesAllowed=x64compatible$', multiLine: true)));
    // 系统太旧和处理器不对用的是同一条提示，自带的那句不说需要什么
    expect(
      section('Messages'),
      contains(
        RegExp(
          r'^WindowsVersionNotSupported=Clash Sing 需要 x64 的 Windows 10 或 11，或 ARM 的 Windows 11。$',
          multiLine: true,
        ),
      ),
    );
  });

  for (final scheme in schemes) {
    test('$scheme:// 注册成 URL 协议，打开命令把整条链接作为一个参数交给 App', () {
      final key = 'Software\\Classes\\$scheme';
      final marker = entry(key, 'URL Protocol');
      // 浏览器只把带空的「URL Protocol」字符串值的键当成协议；写成 ValueType: none 时不会建这个值。
      // 跟随安装模式（HKA）：管理员安装时写 HKLM，所有用户都能用
      expect(
        marker,
        'Root: HKA; Subkey: "$key"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""',
      );

      final command = entry('$key\\shell\\open\\command', '');
      expect(command, isNotNull);
      // Inno 字符串里 "" 是一个引号：实际写进注册表的是 "<安装目录>\clash_sing_app.exe" "%1"。
      // %1 不加引号的话，链接里有空格就被拆成几个参数
      expect(command, endsWith(r'ValueData: """{app}\{#MyAppExeName}"" ""%1"""'));
    });

    test('$scheme:// 覆盖别的客户端留下的注册时，系统一定走到本程序的打开命令', () {
      final key = 'Software\\Classes\\$scheme';
      // shell 的默认值指向别的动作时，系统用那个动作，不用 open
      final verb = entry('$key\\shell', '');
      expect(verb, isNotNull);
      expect(verb, endsWith('ValueData: "open"'));
      // open 下留着 ddeexec 时，系统把链接经 DDE 交给原来的程序
      final dde = registry.indexWhere((l) => l.contains('Subkey: "$key\\shell\\open\\ddeexec";'));
      expect(dde, isNot(-1));
      expect(registry[dde], contains('Flags: deletekey'));
      // 打开命令的键里留着 DelegateExecute 时，系统调用它指向的 COM 处理程序，不用默认值里的命令
      final delegate = entry('$key\\shell\\open\\command', 'DelegateExecute');
      expect(delegate, isNotNull);
      expect(delegate, contains('Flags: deletevalue'));
    });
  }

  group('卸载时只删仍归本程序分派的协议键', () {
    late String remove;
    setUpAll(() {
      remove =
          RegExp(r'procedure RemoveImportLinkProtocols\(\);.*?\nend;', dotAll: true).firstMatch(iss)?.group(0) ?? '';
    });

    test('打开命令与安装时写的逐字一致：命令参数里带着本程序路径的、只差大小写的都不算', () {
      expect(remove, isNotEmpty);
      expect(remove, contains('(Command = Expected)'));
      expect(remove, isNot(contains('Pos(')));
      expect(remove, isNot(contains('CompareText(Trim(Command)')));
    });

    test('安装时清掉的默认动作、ddeexec、DelegateExecute 又被加上的，分派已经归别的程序，不删', () {
      expect(remove, contains("RegValueExists(HKA, Key + '\\shell\\open\\command', 'DelegateExecute')"));
      expect(remove, contains("RegKeyExists(HKA, Key + '\\shell\\open\\ddeexec')"));
      expect(remove, contains("RegQueryStringValue(HKA, Key + '\\shell', '', Verb)"));
    });
  });

  test('别的客户端卸载后留在 HKCU 里的死链接，安装时删掉：系统优先用 HKCU 的，留着就打不开本程序', () {
    String body(String header) => RegExp('$header.*?\\nend;', dotAll: true).firstMatch(iss)?.group(0) ?? '';
    expect(body(r'procedure CurStepChanged\('), contains('RemoveDeadImportLinkProtocols();'));
    final remove = body(r'procedure RemoveDeadImportLinkProtocols\(\);');
    expect(remove, contains("RegQueryStringValue(HKCU, Key + '\\shell\\open\\command', '', Command)"));
    // 程序还在的，是用户装着的另一个客户端，不动；认不出程序路径的（没有 .exe、带环境变量）也不动
    expect(remove, contains('if (P = 0) or (Pos(\'%\', Exe) > 0) or FileExists(Exe) then Continue;'));
    expect(remove, contains('RegDeleteKeyIncludingSubkeys(HKCU, Key)'));
    expect(RegExp('RegDelete').allMatches(remove), hasLength(1));
    for (final scheme in schemes) {
      expect(remove, contains("'$scheme'"));
    }
  });

  test('VC++ 运行库放在程序目录里：全新的 Windows 没有它，缺了 App 打不开；构建时找不到就报错，不打出缺文件的包', () {
    final cmake = File('windows/CMakeLists.txt').readAsStringSync();
    final block = RegExp(r'string\(REGEX REPLACE "/Tools/MSVC/.*?endforeach\(\)', dotAll: true).firstMatch(cmake)?.group(0);
    expect(block, isNotNull);
    expect(block, contains('foreach(VC_DLL msvcp140 vcruntime140 vcruntime140_1)'));
    expect(block, contains('FATAL_ERROR'));
    expect(block, contains(r'DESTINATION "${INSTALL_BUNDLE_LIB_DIR}"'));
    // CMake 自带的模块认不出比它新的 Visual Studio，还会记住升级前的目录
    expect(cmake, isNot(contains('include(InstallRequiredSystemLibraries)')));
  });

  test('x64 电脑不装 ARM 的内核，升级时删掉上一版装的；ARM 电脑两种都装', () {
    String section(String name) =>
        RegExp('^\\[$name\\]\\s*\$(.*?)(?=^\\[)', multiLine: true, dotAll: true).firstMatch(iss)?.group(1) ?? '';
    const arm = r'data\flutter_assets\packages\flutter_sing_box\assets\windows\arm64';
    expect(iss, contains('#define ArmKernelDir   "$arm"'));
    Iterable<String> entries(String name, String key) =>
        section(name).replaceAll('{#ArmKernelDir}', arm).split('\n').map((l) => l.trim()).where((l) => l.startsWith('$key:'));
    // App 是 x64 程序，在 ARM 电脑上模拟运行，插件不一定认得出是 ARM，会去用 amd64 那套；只装 arm64 时 App 打不开
    expect(entries('Files', 'Source').first, contains('Excludes: "\\$arm";'));
    expect(
      entries('Files', 'Source').where((l) => l.contains('Release\\$arm\\*"')).single,
      allOf(contains('DestDir: "{app}\\$arm";'), endsWith('Check: IsArm64')),
    );
    expect(entries('InstallDelete', 'Type'), ['Type: filesandordirs; Name: "{app}\\$arm"; Check: not IsArm64']);
  });

  test('协议的键卸载时不整键删除：别的客户端之后改注册成它们自己的，卸载不能把它们的也删掉', () {
    for (final scheme in schemes) {
      for (final l in registry.where((l) => l.contains('Subkey: "Software\\Classes\\$scheme'))) {
        expect(l, isNot(contains('uninsdeletekey')), reason: l);
      }
    }
    // 卸载时按打开命令是不是指向本程序决定删不删
    final uninstall =
        RegExp(r'procedure CurUninstallStepChanged\(.*?\nend;', dotAll: true).firstMatch(iss)?.group(0) ?? '';
    expect(uninstall, contains('RemoveImportLinkProtocols'));
    for (final scheme in schemes) {
      expect(iss, contains("'$scheme'"));
    }
  });

  test('卸载时每个用户的 Local 和 Roaming 下的 com.clashsing 都删：配置文件在 Local，数据库在 Roaming', () {
    final uninstall =
        RegExp(r'procedure CurUninstallStepChanged\(.*?\nend;', dotAll: true).firstMatch(iss)?.group(0) ?? '';
    // 只删 Local 的话，重装后数据库里还选着旧订阅，它的配置文件却已经没了
    expect(uninstall, contains(r"'\AppData\Local\com.clashsing'"));
    expect(uninstall, contains(r"'\AppData\Roaming\com.clashsing'"));
  });

  test('卸载确认窗口说明所有账户的订阅和设置会一起删除、更新不用卸载，中英文都有', () {
    // [Messages] 里 %n 是换行
    final shown = RegExp(r'^ConfirmUninstall=(.*)$', multiLine: true).firstMatch(section('Messages') ?? '')?.group(1)?.split('%n');
    expect(shown, [
      '确定要卸载 Clash Sing 吗？',
      '这台电脑上所有账户的 Clash Sing 订阅和设置会一起删除，不能恢复。',
      '只是更新的话，点「否」，直接安装新版本，订阅会保留。',
      '',
      'Uninstall Clash Sing?',
      'This also deletes the Clash Sing subscriptions and settings of every account on this PC. This can’t be undone.',
      'To update, click No and install the new version. Your subscriptions will be kept.',
    ]);
  });

  test('系统代理模式下没断开就卸载：关掉 App 开的系统代理，别的代理不动', () {
    final uninstall =
        RegExp(r'procedure CurUninstallStepChanged\(.*?\nend;', dotAll: true).firstMatch(iss)?.group(0) ?? '';
    expect(uninstall, contains('DisableLeftoverSystemProxy();'));
    final disable =
        RegExp(r'procedure DisableLeftoverSystemProxy\(\);.*?\nend;', dotAll: true).firstMatch(iss)?.group(0) ?? '';
    // 只认 App 开启时写的样子：已开启，本机地址，例外只有 <local>
    expect(disable, contains('(Enabled = 0)'));
    expect(disable, contains("(Pos('127.0.0.1:', Server) <> 1)"));
    expect(disable, contains("(Bypass <> '<local>')"));
    // 只关开关。删值再通知系统时，WinINet 会把 ProxyEnable=1 写回来
    expect(RegExp(r'RegWrite\w+\([^)]*\)').allMatches(disable).map((m) => m.group(0)), [
      "RegWriteDWordValue(HKCU, Key, 'ProxyEnable', 0)",
    ]);
    expect(disable, isNot(contains('RegDelete')));
    // 写完通知 WinINet（39 是设置已变，37 是刷新），开着的浏览器才会马上改成直连
    final notify = disable.substring(disable.indexOf('RegWriteDWordValue'));
    expect(notify, contains('InternetSetOption(0, 39, 0, 0)'));
    expect(notify, contains('InternetSetOption(0, 37, 0, 0)'));
  });

  test('开着开机自启卸载：删掉指向本程序的自启项，指向别处的不动', () {
    final uninstall =
        RegExp(r'procedure CurUninstallStepChanged\(.*?\nend;', dotAll: true).firstMatch(iss)?.group(0) ?? '';
    expect(uninstall, contains('RemoveAutoStart();'));
    final remove = RegExp(r'procedure RemoveAutoStart\(\);.*?\nend;', dotAll: true).firstMatch(iss)?.group(0) ?? '';
    // 键和值名与 auto_start_service.dart 写的一致
    final service = File('lib/src/desktop/auto_start_service.dart').readAsStringSync();
    expect(service, contains("_valueName = 'ClashSing'"));
    expect(remove, contains(r"'Software\Microsoft\Windows\CurrentVersion\Run'"));
    expect(remove, contains("RegDeleteValue(HKCU, Key, 'ClashSing')"));
    // App 写的是「"<路径>" --autostart」：带引号的路径在最前面
    expect(remove, contains(r"""'"' + ExpandConstant('{app}\{#MyAppExeName}') + '"'"""));
    expect(remove, contains('Pos(Lowercase(Expected), Lowercase(Command)) <> 1'));
  });

  group('App 内更新：App 用 /INAPPUPDATE=<进程号> 启动安装程序', () {
    String body(String header) => RegExp('$header.*?\\nend;', dotAll: true).firstMatch(iss)?.group(0) ?? '';

    test('安装程序做完所有事以后重新打开 App：装好了、没有装成（文件被占用、磁盘满）都打开', () {
      // 退出时才打开：装完后还要设置服务目录的权限，App 先打开的话，这时点连接会失败
      final exit = body(r'procedure DeinitializeSetup\(\);');
      expect(exit, contains('if IsInAppUpdate and AppClosed then'));
      // 用原来那个用户的身份，不带管理员权限
      expect(exit, contains(r"ExecAsOriginalUser(ExpandConstant('{app}\{#MyAppExeName}')"));
      expect(body(r'function PrepareToInstall\('), contains('AppClosed := True'));
      // 别处不再打开一次；向导最后一页的「运行」只在有界面时出现
      final run = RegExp(r'^\[Run\]\s*$(.*?)(?=^\[)', multiLine: true, dotAll: true).firstMatch(iss)!.group(1)!;
      final entries = run.split('\n').where((l) => l.startsWith('Filename:')).toList();
      expect(entries.single, allOf(contains('postinstall'), contains('skipifsilent')));
    });

    test('管理员确认通过后告诉 App：App 看到这个互斥量才退出，点「否」时不退出', () {
      final init = body(r'function InitializeSetup: Boolean;');
      expect(init, contains('if IsInAppUpdate then'));
      expect(init, contains("CreateMutex('$installerReadyMutex')"));
    });

    test('先等 App 自己退出（停内核、写回系统代理），等不到才强制结束', () {
      final prepare = body(r'function PrepareToInstall\(');
      final wait = prepare.indexOf('WaitAppExited');
      expect(wait, isNot(-1));
      expect(wait, lessThan(prepare.indexOf('taskkill')));
      // 看进程在不在，不看 App 单实例用的互斥量：标准用户输入别的管理员的密码时，安装程序换了用户，
      // 打不开那个互斥量，会当成 App 已经退出
      final exited = body(r'function WaitAppExited: Boolean;');
      expect(exited, contains('tasklist'));
      // 只等发起更新的那个进程：别的登录用户也开着 App 时，按名字找会一直等到超时
      expect(exited, contains('PID eq '));
      expect(exited, contains('IntToStr(UpdatingAppPid)'));
      // 会拼进以管理员权限执行的命令，所以只认数字
      expect(body(r'function UpdatingAppPid: Integer;'), contains("StrToIntDef(ExpandConstant('{param:INAPPUPDATE|}'), 0)"));
      expect(exited, isNot(contains('CheckForMutexes')));
    });
  });
}
