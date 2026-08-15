<#
.SYNOPSIS
  Clash Sing Windows 一键打包脚本

.DESCRIPTION
  自动探测 Inno Setup / Flutter，构建 release 产物并用 ISCC 编译安装包。
  产物：build\installer\ClashSing-Setup-<version>.exe

  图标（assets\desktop\logo.ico）由 .\scripts\appicon.ps1 生成。

.EXAMPLE
  .\scripts\build_windows.ps1

.NOTES
  首次运行若被 PowerShell 执行策略拦截：
    powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1
#>
$ErrorActionPreference = 'Stop'

# 切到项目根（本脚本位于 scripts/ 下，上一级即项目根）
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$issFile = 'setup.iss'

# Inno Setup 专用探测：注册表优先（per-user / per-machine 安装均记录于此），
# 文件系统通配符兜底。注册表最可靠，不怕安装路径或版本号变化。
function Find-ISCC {
  $regBases = @(
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
  )
  foreach ($b in $regBases) {
    $entry = Get-ChildItem "$b\Inno Setup*_is1" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($entry) {
      $loc = (Get-ItemProperty $entry.PSPath -ErrorAction SilentlyContinue).InstallLocation
      if ($loc) {
        $cand = Join-Path $loc 'ISCC.exe'
        if (Test-Path $cand) { return $cand }
      }
    }
  }
  $patterns = @(
    "$env:LOCALAPPDATA\Programs\Inno Setup*\ISCC.exe",
    'C:\Program Files (x86)\Inno Setup*\ISCC.exe',
    'C:\Program Files\Inno Setup*\ISCC.exe'
  )
  foreach ($p in $patterns) {
    $hits = Get-ChildItem -Path $p -ErrorAction SilentlyContinue
    if ($hits) { return ($hits | Sort-Object FullName -Descending | Select-Object -First 1).FullName }
  }
  throw '未找到 Inno Setup (ISCC.exe)，请确认已安装'
}

# 1. Flutter build windows (release)
Write-Host '== Flutter build windows (release) ==' -ForegroundColor Cyan
if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw '未找到 flutter，请确认 Flutter SDK 已加入 PATH'
}
& flutter build windows --release
if ($LASTEXITCODE -ne 0) { throw "flutter build 失败 (exit code $LASTEXITCODE)" }

$releaseDir = 'build\windows\x64\runner\Release'
if (-not (Test-Path "$releaseDir\clash_sing_app.exe")) {
  throw "未找到构建产物 $releaseDir\clash_sing_app.exe，请确认 Flutter 构建成功"
}

# 2. Inno Setup 编译安装包
Write-Host '== Inno Setup 编译安装包 ==' -ForegroundColor Cyan
# 从 pubspec.yaml 解析版本号（剥离 +build 后缀），经 ISCC /D 注入 setup.iss，
# 统一版本号来源，避免 setup.iss 与 pubspec.yaml 双写漂移。
if (-not (Test-Path 'pubspec.yaml')) { throw '未找到 pubspec.yaml' }
if ((Get-Content 'pubspec.yaml' -Raw) -notmatch '(?m)^version:\s*([^\s#]+)') {
  throw '未能从 pubspec.yaml 解析 version 字段'
}
$appVersion = ($Matches[1] -split '\+')[0]
$iscc = Find-ISCC
Write-Host ("  ISCC:  {0}" -f $iscc)
Write-Host ("  版本:  {0}" -f $appVersion)
& $iscc "/DMyAppVersion=$appVersion" $issFile
if ($LASTEXITCODE -ne 0) { throw "ISCC 编译失败 (exit code $LASTEXITCODE)" }

# 3. 报告产物
$installer = Get-ChildItem 'build\installer\ClashSing-Setup-*.exe' |
  Sort-Object LastWriteTime -Descending | Select-Object -First 1

Write-Host ''
Write-Host '== 完成 ==' -ForegroundColor Green
Write-Host ("  安装包: {0}" -f $installer.FullName)
Write-Host ("  大小:   {0} MB" -f [math]::Round($installer.Length / 1MB, 2))
