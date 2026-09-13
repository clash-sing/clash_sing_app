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
#define MyAppURL       "https://github.com/clash-sing/clash_sing"
#define MyAppExeName   "clash_sing_app.exe"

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

[Files]
; 主程序及其依赖。
; 三个运行时二进制(sing-box.exe / libcronet.dll / clash_sing_helper.exe) 是 Flutter asset，
; App 首次启动时由 flutter_sing_box 释放到 %LocalAppData%\com.clashsing\...，安装器无需也无法触及
; （安装目录 Program Files 在运行时只读）。
Source: "build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
; 桌面图标：自动创建，无需用户勾选
Name: "{commondesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"

[Run]
; 安装完成可选启动 App（App 启动时会释放二进制并按需安装系统服务）
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#MyAppName}}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
; 卸载兜底：停止并删除 Windows 服务 clash_sing_service
; （该服务由 App 运行时通过 clash_sing_helper.exe 安装，卸载器负责确保清理干净）
Filename: "{sys}\sc.exe"; Parameters: "stop clash_sing_service";   Flags: runhidden; RunOnceId: "StopSvc"
Filename: "{sys}\sc.exe"; Parameters: "delete clash_sing_service"; Flags: runhidden; RunOnceId: "DeleteSvc"

[Code]

// 安装前关闭正在运行的应用:先温和请求,再强制结束。
// 应用开启「最小化到托盘」时会把安装器发出的 WM_CLOSE 拦截为隐藏窗口而非退出,
// Inno 的 Restart Manager 同样关不掉它,必须强制结束才能释放被占用的安装文件。
function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  ResultCode: Integer;
begin
  Result := '';
  Exec(ExpandConstant('{cmd}'), '/C taskkill /IM "{#MyAppExeName}"', '',
    SW_HIDE, ewWaitUntilTerminated, ResultCode);
  // 等待应用自行退出(含托盘图标清理)
  Sleep(2000);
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

// 卸载时遍历所有用户 profile，清理每个人的 %LocalAppData%\com.clashsing。
// 不用 [UninstallDelete]+{localappdata}：后者在 admin 卸载模式下解析到管理员账户目录，
// 而非实际使用 App 的用户目录（Inno Setup 的 UsedUserAreasWarning）。遍历所有用户最彻底。
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  UsersDir, Target: String;
  FindRec: TFindRec;
begin
  if CurUninstallStep <> usPostUninstall then Exit;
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
      end;
    until not FindNext(FindRec);
  finally
    FindClose(FindRec);
  end;
end;
