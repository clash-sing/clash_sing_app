; ============================================================================
;  Clash Sing — Windows 安装脚本 (Inno Setup 6.4+)
;
;  前置：flutter build windows --release（产物在 build\windows\x64\runner\Release）
;  编译：ISCC setup.iss  →  产物 build\installer\ClashSing-Setup-<ver>.exe
;
;  说明：开源应用，不做代码签名。首次安装 SmartScreen 会提示，点「仍要运行」即可。
; ============================================================================

#define MyAppName      "Clash Sing"
#define MyAppVersion   "1.3.0"   ; 与 pubspec.yaml 的 version 保持同步
#define MyAppPublisher "com.cs"
#define MyAppURL       "https://github.com/clash-sing/clash_sing"
#define MyAppExeName   "clash_sing_app.exe"

[Setup]
; 固定 AppId（升级时识别同一应用的关键）；沿用项目原有 GUID
AppId={{551cb33b-e666-5f0e-97cc-656f576e8141}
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
OutputBaseFilename=ClashSing-Setup-{#MyAppVersion}
SetupIconFile=assets\desktop\logo.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern

[Languages]
; Inno Setup 的英文默认语言是根目录的 Default.isl（Languages\ 子目录放其他语言）。
; 官方安装包不含中文 .isl（中文为社区维护的 Unofficial 语言），故默认英文向导。
; App 本身是中文，向导语言影响很小。
; 若要中文向导：从 https://github.com/jrsoftware/issrc 的 Files/Languages/Unofficial/
; 下载 ChineseSimplified.isl 放到 installer\languages\，并改用
; MessagesFile: "compiler:Default.isl; installer\languages\ChineseSimplified.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Files]
; 主程序及其依赖。
; 三个运行时二进制(sing-box.exe / libcronet.dll / clash_sing_helper.exe) 是 Flutter asset，
; App 首次启动时由 flutter_sing_box 释放到 %LocalAppData%\com.cs\...，安装器无需也无法触及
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

[UninstallDelete]
; 清理 App 运行时释放到 LocalAppData 的二进制与缓存。
; 注意：{localappdata} 指向「执行卸载的 Windows 账户」目录 —— 单用户场景有效；
;       若多账户共用本机，其他账户的残留需手动清理。
Type: filesandordirs; Name: "{localappdata}\com.cs"
