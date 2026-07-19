<#
.SYNOPSIS
  Clash Sing Windows 一键打包脚本

.DESCRIPTION
  自动探测 ImageMagick / Inno Setup / Flutter，构建 release 产物并用 ISCC 编译安装包。
  产物：build\installer\ClashSing-Setup-<version>.exe

.PARAMETER RebuildIcon
  从源 logo 重新生成 logo.ico 与 app_icon.ico（默认跳过，沿用现有图标）。

.PARAMETER LogoSrc
  源 logo 的绝对路径（仅 -RebuildIcon 时使用）。换机器/换源图时改这里。

.EXAMPLE
  .\scripts\build_windows.ps1
  .\scripts\build_windows.ps1 -RebuildIcon
  .\scripts\build_windows.ps1 -RebuildIcon -LogoSrc D:\path\to\logo.png

.NOTES
  首次运行若被 PowerShell 执行策略拦截：
    powershell -ExecutionPolicy Bypass -File scripts\build_windows.ps1
#>
param(
  [switch]$RebuildIcon,
  [string]$LogoSrc = 'D:\projs_dg\docs\logo.png'
)

$ErrorActionPreference = 'Stop'

# 切到项目根（本脚本位于 scripts/ 下，上一级即项目根）
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$logoIco = 'assets\desktop\logo.ico'
$appIco  = 'windows\runner\resources\app_icon.ico'
$issFile = 'setup.iss'

# 通配符探测工具路径；多版本共存时取最高版本号
function Find-Tool {
  param([string[]]$Patterns, [string]$DisplayName)
  foreach ($p in $Patterns) {
    $hits = Get-ChildItem -Path $p -ErrorAction SilentlyContinue
    if ($hits) {
      return ($hits | Sort-Object FullName -Descending | Select-Object -First 1).FullName
    }
  }
  throw "未找到 $DisplayName，请确认已安装。尝试过的模式: $($Patterns -join ', ')"
}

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

# 1. (可选) 重新生成图标
if ($RebuildIcon) {
  Write-Host '== 重新生成图标 ==' -ForegroundColor Cyan
  if (-not (Test-Path $LogoSrc)) { throw "源 logo 不存在: $LogoSrc" }
  $magick = Find-Tool -DisplayName 'ImageMagick (magick.exe)' -Patterns @(
    'C:\Program Files\ImageMagick*\magick.exe',
    'C:\Program Files (x86)\ImageMagick*\magick.exe',
    "$env:LOCALAPPDATA\Programs\ImageMagick*\magick.exe"
  )
  & $magick $LogoSrc -background none -define icon:auto-resize=256,128,64,48,32,24,16 $logoIco
  if (-not (Test-Path $logoIco)) { throw 'logo.ico 生成失败' }
  Copy-Item $logoIco $appIco -Force
  Write-Host "  已刷新图标: $logoIco , $appIco" -ForegroundColor Green
}

# 2. Flutter build windows (release)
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

# 3. Inno Setup 编译安装包
Write-Host '== Inno Setup 编译安装包 ==' -ForegroundColor Cyan
$iscc = Find-ISCC
& $iscc $issFile
if ($LASTEXITCODE -ne 0) { throw "ISCC 编译失败 (exit code $LASTEXITCODE)" }

# 4. 报告产物
$installer = Get-ChildItem 'build\installer\ClashSing-Setup-*.exe' |
  Sort-Object LastWriteTime -Descending | Select-Object -First 1

Write-Host ''
Write-Host '== 完成 ==' -ForegroundColor Green
Write-Host ("  安装包: {0}" -f $installer.FullName)
Write-Host ("  大小:   {0} MB" -f [math]::Round($installer.Length / 1MB, 2))
