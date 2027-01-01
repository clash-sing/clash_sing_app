; ============================================================================
;  Clash Sing — Windows 安装脚本 (Inno Setup 7.0.2+，依赖官方 ChineseSimplified.isl)
;
;  前置：flutter build windows --release（产物在 build\windows\x64\runner\Release）
;  编译：ISCC setup.iss  →  产物 build\installer\ClashSing-Setup-<ver>.exe
;
;  说明：开源应用，不做代码签名。首次安装 SmartScreen 会提示，点「仍要运行」即可。
; ============================================================================

#define MyAppName      "Clash Sing"
; 版本号由 build_windows.ps1 从 pubspec.yaml 读取后经 ISCC /D 注入；
; #ifndef 兜底：手动 ISCC 编译 setup.iss 时仍可编译，但产物版本可能与 App 不一致，
; 正式打包务必走 .\scripts\build_windows.ps1。
#ifndef MyAppVersion
  #define MyAppVersion "0.0.0"
#endif
#define MyAppPublisher "com.clashsing"
#define MyAppURL       "https://github.com/clash-sing/clash_sing_app"
#define MyAppExeName   "clash_sing_app.exe"
; ARM 版的内核等三个运行时二进制在产物里的位置
#define ArmKernelDir   "data\flutter_assets\packages\flutter_sing_box\assets\windows\arm64"

[Setup]
; 固定 AppId（升级识别同一应用的关键）
AppId={{ACFC5703-1448-4E23-8B9B-EBFA8342D267}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
AppUpdatesURL={#MyAppURL}
VersionInfoCompany={#MyAppPublisher}
VersionInfoProductName={#MyAppName}
DefaultDirName={autopf}\ClashSing
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
; 装到 Program Files，必须管理员权限
PrivilegesRequired=admin
; Flutter 和 Go 都不再支持更早的系统。不写时安装程序放行到 Windows 7，装完打不开
MinVersion=10.0
ArchitecturesInstallIn64BitMode=x64compatible
ArchitecturesAllowed=x64compatible
OutputDir=build\installer
OutputBaseFilename=ClashSing-Setup-{#MyAppVersion}-x64
SetupIconFile=windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2
SolidCompression=yes
; dynamic：跟随 Windows 深浅色设置自动切换向导外观（Inno Setup 6.6.0+）
WizardStyle=modern dynamic

[Languages]
; 向导使用官方简体中文语言文件：Inno Setup 7.0.2 起官方自带 ChineseSimplified.isl
; （位于编译器 Languages\ 目录；此前中文为社区维护的 Unofficial 语言，需自行下载）。
; App 本身是中文，向导语言与其保持一致；单一语言不会弹出语言选择框。
Name: "chinesesimplified"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"

[Messages]
; 系统太旧、处理器不对时都弹这一句；自带的那句不说需要什么系统
WindowsVersionNotSupported=Clash Sing 需要 x64 的 Windows 10 或 11，或 ARM 的 Windows 11。
; 卸载会删掉每个账户的数据（见 CurUninstallStepChanged），自带的那句不说。向导只有中文，所以中英文写在一起。
; 静默卸载（/SILENT、/VERYSILENT）不显示这个窗口
ConfirmUninstall=确定要卸载 Clash Sing 吗？%n这台电脑上所有账户的 Clash Sing 订阅和设置会一起删除，不能恢复。%n只是更新的话，点「否」，直接安装新版本，订阅会保留。%n%nUninstall Clash Sing?%nThis also deletes the Clash Sing subscriptions and settings of every account on this PC. This can’t be undone.%nTo update, click No and install the new version. Your subscriptions will be kept.

[Files]
; 主程序及其依赖。
; 三个运行时二进制(sing-box.exe / libcronet.dll / clash_sing_helper.exe) 是 Flutter asset，
; App 首次启动时由 flutter_sing_box 释放到 %LocalAppData%\com.clashsing\...，安装器无需也无法触及
; （安装目录 Program Files 在运行时只读）。
; x64 和 ARM 两种处理器的各几十 MB，x64 电脑不装 ARM 的。ARM 电脑装的也是这个 x64 安装包，两种都装：
; App 在那里是模拟运行的 x64 程序，插件不一定认得出是 ARM，会用 x64 那套
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Excludes: "\{#ArmKernelDir}"; Flags: recursesubdirs ignoreversion createallsubdirs
Source: "build\windows\x64\runner\Release\{#ArmKernelDir}\*"; DestDir: "{app}\{#ArmKernelDir}"; Flags: ignoreversion; Check: IsArm64

[InstallDelete]
; v2.4.0 及更早的版本在 x64 电脑上也装了 ARM 的，升级时删掉
Type: filesandordirs; Name: "{app}\{#ArmKernelDir}"; Check: not IsArm64

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
; 桌面图标：自动创建，无需用户勾选
Name: "{commondesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"

[Registry]
; 一键导入：订阅面板的「导入到 Clash」等按钮打开 clash://install-config?url=… 这类链接，
; 浏览器按下面的注册交给 App（第二个实例把链接转给已在运行的窗口，见 windows/runner/main.cpp）。
; 和 Android 认的是同一组（lib/src/common/import_link.dart）。HKA 在管理员安装时是 HKLM，所有用户都能用；
; 用户自己的 HKCU 里有别的客户端注册的同名协议时，系统优先用 HKCU 的那个。
; 不加 uninsdeletekey：别的客户端之后改注册成它们自己的，卸载时不能整键删掉，见 RemoveImportLinkProtocols。
; 覆盖别的客户端留下的注册时：shell 的默认值指向别的动作、open 下留着 ddeexec、或打开命令的键里留着
; DelegateExecute，系统都不走下面的打开命令，所以默认动作写成 open，并删掉 ddeexec 和 DelegateExecute
Root: HKA; Subkey: "Software\Classes\clash"; ValueType: string; ValueName: ""; ValueData: "URL:Clash Sing"
Root: HKA; Subkey: "Software\Classes\clash"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\clash\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"",0"
Root: HKA; Subkey: "Software\Classes\clash\shell"; ValueType: string; ValueName: ""; ValueData: "open"
Root: HKA; Subkey: "Software\Classes\clash\shell\open\ddeexec"; ValueType: none; Flags: deletekey
Root: HKA; Subkey: "Software\Classes\clash\shell\open\command"; ValueType: none; ValueName: "DelegateExecute"; Flags: deletevalue
Root: HKA; Subkey: "Software\Classes\clash\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"" ""%1"""
Root: HKA; Subkey: "Software\Classes\clashmeta"; ValueType: string; ValueName: ""; ValueData: "URL:Clash Sing"
Root: HKA; Subkey: "Software\Classes\clashmeta"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\clashmeta\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"",0"
Root: HKA; Subkey: "Software\Classes\clashmeta\shell"; ValueType: string; ValueName: ""; ValueData: "open"
Root: HKA; Subkey: "Software\Classes\clashmeta\shell\open\ddeexec"; ValueType: none; Flags: deletekey
Root: HKA; Subkey: "Software\Classes\clashmeta\shell\open\command"; ValueType: none; ValueName: "DelegateExecute"; Flags: deletevalue
Root: HKA; Subkey: "Software\Classes\clashmeta\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"" ""%1"""
Root: HKA; Subkey: "Software\Classes\sing-box"; ValueType: string; ValueName: ""; ValueData: "URL:Clash Sing"
Root: HKA; Subkey: "Software\Classes\sing-box"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\sing-box\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"",0"
Root: HKA; Subkey: "Software\Classes\sing-box\shell"; ValueType: string; ValueName: ""; ValueData: "open"
Root: HKA; Subkey: "Software\Classes\sing-box\shell\open\ddeexec"; ValueType: none; Flags: deletekey
Root: HKA; Subkey: "Software\Classes\sing-box\shell\open\command"; ValueType: none; ValueName: "DelegateExecute"; Flags: deletevalue
Root: HKA; Subkey: "Software\Classes\sing-box\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\{#MyAppExeName}"" ""%1"""

[Run]
; 安装完成可选启动 App（App 启动时会释放二进制并按需安装系统服务）
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#MyAppName}}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
; 卸载兜底：停止并删除 Windows 服务 clash_sing_service
; （该服务由 App 运行时通过 clash_sing_helper.exe 安装，卸载器负责确保清理干净）
Filename: "{sys}\sc.exe"; Parameters: "stop clash_sing_service";   Flags: runhidden; RunOnceId: "StopSvc"
Filename: "{sys}\sc.exe"; Parameters: "delete clash_sing_service"; Flags: runhidden; RunOnceId: "DeleteSvc"

[Code]

var
  // App 内更新：App 已经关了
  AppClosed: Boolean;

// App 内更新时 App 用 /INAPPUPDATE=<自己的进程号> 启动安装程序（lib/src/desktop/windows_installer.dart）。
// 只认数字：它会拼进下面以管理员权限执行的命令
function UpdatingAppPid: Integer;
begin
  Result := StrToIntDef(ExpandConstant('{param:INAPPUPDATE|}'), 0);
end;

function IsInAppUpdate: Boolean;
begin
  Result := UpdatingAppPid > 0;
end;

// 走到这里时管理员确认已经通过。App 看到这个互斥量才退出；点「否」时没有它，App 照常运行
function InitializeSetup: Boolean;
begin
  if IsInAppUpdate then
    CreateMutex('clash_sing_app.installer_ready');
  Result := True;
end;

// App 内更新：最后重新打开 App，没有装成（文件被占用、磁盘满）时也打开，不留用户自己去找。
// 不放在 [Run] 里：那时服务目录的权限还没有设好（ApplyServiceDirACL），App 里点连接会失败。
// 安装程序有管理员权限，App 要用原来那个用户的身份打开
procedure DeinitializeSetup();
var
  ResultCode: Integer;
begin
  if IsInAppUpdate and AppClosed then
    ExecAsOriginalUser(ExpandConstant('{app}\{#MyAppExeName}'), '', '', SW_SHOWNORMAL, ewNoWait, ResultCode);
end;

// 等 App 自己退出（停内核、写回系统代理），最多等 30 秒多。
// 不看 App 单实例用的互斥量：标准用户输入别的管理员的密码时，安装程序换了用户，打不开它，会当成已经退出。
// 只等发起更新的那个进程：别的登录用户也可能开着 App
function WaitAppExited: Boolean;
var
  I, ResultCode: Integer;
begin
  Result := False;
  for I := 1 to 60 do
  begin
    // 找到进程时 find 返回 0，没有时返回 1
    if Exec(ExpandConstant('{cmd}'),
      '/C tasklist /NH /FI "PID eq ' + IntToStr(UpdatingAppPid) + '" | find /I "{#MyAppExeName}"', '',
      SW_HIDE, ewWaitUntilTerminated, ResultCode) and (ResultCode = 1) then
    begin
      Result := True;
      Exit;
    end;
    Sleep(500);
  end;
end;

// 安装前关闭正在运行的应用:先温和请求,再强制结束。
// 应用开启「最小化到托盘」时会把安装器发出的 WM_CLOSE 拦截为隐藏窗口而非退出,
// Inno 的 Restart Manager 同样关不掉它,必须强制结束才能释放被占用的安装文件。
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  Result := '';
  AppClosed := True;
  if not IsInAppUpdate or not WaitAppExited then
  begin
    Exec(ExpandConstant('{cmd}'), '/C taskkill /IM "{#MyAppExeName}"', '',
      SW_HIDE, ewWaitUntilTerminated, ResultCode);
    // 等待应用自行退出(含托盘图标清理)
    Sleep(2000);
  end;
  Exec(ExpandConstant('{cmd}'), '/C taskkill /F /IM "{#MyAppExeName}"', '',
    SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

// 卸载前强制结束正在运行的应用(含托盘隐藏状态),避免文件被占用导致卸载失败
function InitializeUninstall: Boolean;
var
  ResultCode: Integer;
begin
  Exec(ExpandConstant('{cmd}'), '/C taskkill /F /IM "{#MyAppExeName}"', '',
    SW_HIDE, ewWaitUntilTerminated, ResultCode);
  Result := True;
end;

// 对单个目录：takeown /A 把 owner 设为 Administrators（不受系统语言影响）→
// icacls /reset 清除显式/继承 ACE → 设置 SYSTEM/Administrators Full、Users RX。
// 失败写安装日志；helper 部署时仍会严格复核 owner/reparse 并中止不安全路径。
procedure ApplyServiceDirACL(Dir: String);
var
  ResultCode: Integer;
begin
  Exec(ExpandConstant('{sys}\takeown.exe'), '/F "' + Dir + '" /A',
    '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  if ResultCode <> 0 then Log('takeown /A failed: ' + Dir);
  Exec(ExpandConstant('{sys}\icacls.exe'), '"' + Dir + '" /reset',
    '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  if ResultCode <> 0 then Log('icacls /reset failed: ' + Dir);
  Exec(ExpandConstant('{sys}\icacls.exe'),
    '"' + Dir + '" /inheritance:r /grant:r ' +
    '"*S-1-5-18:(OI)(CI)F" "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-32-545:(OI)(CI)RX"',
    '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
  if ResultCode <> 0 then Log('icacls grant failed: ' + Dir);
end;

// 有的客户端卸载后，把协议注册留在用户自己的 HKCU 里。系统优先用 HKCU 的，留着的话导入链接打不开本程序。
// 只删打开命令指向的程序已经不在的；还在的是用户装着的另一个客户端，不动。认不出程序路径的也不动。
// 打开命令有带引号和不带引号两种写法，路径里可能有空格，所以取到第一个 .exe 为止。
procedure RemoveDeadImportLinkProtocols();
var
  Schemes: TArrayOfString;
  I, P: Integer;
  Key, Command, Exe: String;
begin
  Schemes := ['clash', 'clashmeta', 'sing-box'];
  for I := 0 to GetArrayLength(Schemes) - 1 do
  begin
    Key := 'Software\Classes\' + Schemes[I];
    if not RegQueryStringValue(HKCU, Key + '\shell\open\command', '', Command) then Continue;
    P := Pos('.exe', Lowercase(Command));
    Exe := Copy(Command, 1, P + 3);
    StringChangeEx(Exe, '"', '', True);
    if (P = 0) or (Pos('%', Exe) > 0) or FileExists(Exe) then Continue;
    if not RegDeleteKeyIncludingSubkeys(HKCU, Key) then
      Log('Failed to delete ' + Key);
  end;
end;

// 安装完成时预建 ProgramData 服务部署目录并设置 owner/ACL（SID，避免本地化组名）。
// 二进制本身由 App 首次安装服务时经提权 helper 部署。
procedure CurStepChanged(CurStep: TSetupStep);
var
  TargetDir, BinDir: String;
begin
  if CurStep <> ssPostInstall then Exit;
  RemoveDeadImportLinkProtocols();
  TargetDir := ExpandConstant('{commonappdata}\ClashSing');
  BinDir := TargetDir + '\bin';
  ForceDirectories(BinDir);
  ApplyServiceDirACL(TargetDir);
  ApplyServiceDirACL(BinDir);
end;

// 等待 clash_sing_service 退出（最多 15 秒）；服务不存在直接返回。
procedure WaitServiceStopped();
var
  I, ResultCode: Integer;
begin
  for I := 1 to 30 do
  begin
    Exec(ExpandConstant('{sys}\sc.exe'), 'query clash_sing_service', '',
      SW_HIDE, ewWaitUntilTerminated, ResultCode);
    if ResultCode = 1060 then Exit;
    Exec(ExpandConstant('{cmd}'),
      '/C sc query clash_sing_service | findstr /I "STOPPED"', '',
      SW_HIDE, ewWaitUntilTerminated, ResultCode);
    if ResultCode = 0 then Exit;
    Sleep(500);
  end;
end;

// 卸载时删掉一键导入的协议注册（[Registry] 段）。只删仍归本程序分派的：打开命令与安装时写的
// 逐字一致，并且安装时清掉的默认动作、ddeexec、DelegateExecute 没有被重新加上。
// 别的客户端之后改注册成它们自己的（命令参数里带着本程序路径的也算），留着。
procedure RemoveImportLinkProtocols();
var
  Schemes: TArrayOfString;
  I: Integer;
  Key, Command, Expected, Verb: String;
begin
  Schemes := ['clash', 'clashmeta', 'sing-box'];
  Expected := '"' + ExpandConstant('{app}\{#MyAppExeName}') + '" "%1"';
  for I := 0 to GetArrayLength(Schemes) - 1 do
  begin
    Key := 'Software\Classes\' + Schemes[I];
    if not RegQueryStringValue(HKA, Key + '\shell\open\command', '', Command) or
       not (Command = Expected) then
      Continue;
    if RegValueExists(HKA, Key + '\shell\open\command', 'DelegateExecute') or
       RegKeyExists(HKA, Key + '\shell\open\ddeexec') then
      Continue;
    if RegQueryStringValue(HKA, Key + '\shell', '', Verb) and (Verb <> '') and
       (CompareText(Verb, 'open') <> 0) then
      Continue;
    RegDeleteKeyIncludingSubkeys(HKA, Key);
  end;
end;

// 通知 WinINet 代理设置已变（INTERNET_OPTION_SETTINGS_CHANGED / INTERNET_OPTION_REFRESH）
function InternetSetOption(hInternet: NativeInt; dwOption: Cardinal; lpBuffer: NativeInt;
  dwBufferLength: Cardinal): Boolean;
external 'InternetSetOptionW@wininet.dll stdcall';

// 系统代理模式下没断开就卸载时，App 被强制结束，来不及关掉自己开的系统代理；卸载后
// 127.0.0.1 上已经没有程序监听，浏览器上不了网。这里关掉它。
// 只认 App 开启系统代理时写的样子：已开启、地址是 127.0.0.1:<端口>、例外只有 <local>。
// 只把 ProxyEnable 改成 0，地址和例外不动，不还原开启系统代理之前的设置。
// 改的是运行卸载器的账户的 HKCU：用另一个管理员账户的凭据卸载时，改不到使用 App 的那个账户。
procedure DisableLeftoverSystemProxy();
var
  Key, Server, Bypass: String;
  Enabled: Cardinal;
begin
  Key := 'Software\Microsoft\Windows\CurrentVersion\Internet Settings';
  if not RegQueryDWordValue(HKCU, Key, 'ProxyEnable', Enabled) or (Enabled = 0) then
    Exit;
  if not RegQueryStringValue(HKCU, Key, 'ProxyServer', Server) or
     (Pos('127.0.0.1:', Server) <> 1) then
    Exit;
  if not RegQueryStringValue(HKCU, Key, 'ProxyOverride', Bypass) or (Bypass <> '<local>') then
    Exit;
  if not RegWriteDWordValue(HKCU, Key, 'ProxyEnable', 0) then
  begin
    Log('Failed to write ProxyEnable');
    Exit;
  end;
  if not InternetSetOption(0, 39, 0, 0) or not InternetSetOption(0, 37, 0, 0) then
    Log('InternetSetOption failed');
end;

// 卸载时开着「开机自启」：App 写在 Run 键下的值会留下，指向已经删掉的程序。只删指向本程序的
// （App 写的是「"<路径>" --autostart」）。和上面的系统代理一样，改的是运行卸载器的账户的 HKCU。
procedure RemoveAutoStart();
var
  Key, Command, Expected: String;
begin
  Key := 'Software\Microsoft\Windows\CurrentVersion\Run';
  Expected := '"' + ExpandConstant('{app}\{#MyAppExeName}') + '"';
  if not RegQueryStringValue(HKCU, Key, 'ClashSing', Command) or
     (Pos(Lowercase(Expected), Lowercase(Command)) <> 1) then
    Exit;
  if not RegDeleteValue(HKCU, Key, 'ClashSing') then
    Log('Failed to delete the auto start value');
end;

// 「代理已断开」通知用的名字和图标是 App 发第一条时登记的（windows/runner/stopped_notice.cpp），
// 通知设置里的那一项是系统记的。和开机自启一样，只管运行卸载程序的这个用户。
procedure RemoveNoticeRegistration();
begin
  RegDeleteKeyIncludingSubkeys(HKCU, 'Software\Classes\AppUserModelId\com.clashsing.clash_sing_app');
  RegDeleteKeyIncludingSubkeys(HKCU,
    'Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\com.clashsing.clash_sing_app');
end;

// 卸载时遍历所有用户 profile，清理每个人的 %LocalAppData%\com.clashsing（订阅配置文件、MMKV）
// 和 %AppData%\com.clashsing（Roaming，数据库 clash_sing.db；目录名来自 Runner.rc 的 CompanyName）。
// 只删 Local 的话，重装后数据库里仍选着旧订阅，它的配置文件却已经没了。
// 不用 [UninstallDelete]+{localappdata}/{userappdata}：后者在 admin 卸载模式下解析到管理员账户目录，
// 而非实际使用 App 的用户目录（Inno Setup 的 UsedUserAreasWarning）。遍历所有用户最彻底。
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  UsersDir, Target, DataDir, BinDir, HelperPath: String;
  FindRec: TFindRec;
  ResultCode: Integer;
begin
  if CurUninstallStep <> usPostUninstall then Exit;

  RemoveImportLinkProtocols();
  DisableLeftoverSystemProxy();
  RemoveAutoStart();
  RemoveNoticeRegistration();

  // 等待服务退出后，用 ProgramData 下的 helper cleanup 安全删除已知文件；
  // cleanup 返回 0 才 DeleteFile 自身，最后只 RemoveDir（不递归跟随 junction）。
  WaitServiceStopped();
  DataDir := ExpandConstant('{commonappdata}\ClashSing');
  BinDir := DataDir + '\bin';
  HelperPath := BinDir + '\clash_sing_helper.exe';
  if FileExists(HelperPath) then
  begin
    Exec(HelperPath, 'cleanup', '', SW_HIDE, ewWaitUntilTerminated, ResultCode);
    if ResultCode = 0 then
      DeleteFile(HelperPath);
  end;
  RemoveDir(BinDir);
  RemoveDir(DataDir);

  UsersDir := GetEnv('SystemDrive') + '\Users\';
  if FindFirst(UsersDir + '*', FindRec) then
  try
    repeat
      if (FindRec.Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0) and
         (FindRec.Name <> '.') and (FindRec.Name <> '..') then
      begin
        Target := UsersDir + FindRec.Name + '\AppData\Local\com.clashsing';
        if DirExists(Target) then
          DelTree(Target, True, True, True);
        Target := UsersDir + FindRec.Name + '\AppData\Roaming\com.clashsing';
        if DirExists(Target) then
          DelTree(Target, True, True, True);
      end;
    until not FindNext(FindRec);
  finally
    FindClose(FindRec);
  end;
end;
