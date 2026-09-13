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

# Inno Setup 专用探测：注册表（per-user / per-machine 安装均记录于此）与文件系统
# 通配符两个来源收集全部候选，取版本最高者。多版本并存时"命中即返回"会依赖枚举
# 顺序（CI runner 预装 6.x + 新装 7.x 时曾因此选中 6.x 导致编译 setup.iss 失败），
# 版本号解析自注册表 DisplayName（如 "Inno Setup 7.1.0"）或目录名（如 "Inno Setup 6"）；
# 不用 ISCC.exe 的 VersionInfo——实测 7.1.0 未填版本资源（读出 0.0.0.0）。
function Find-ISCC {
  # 从文本（DisplayName 或安装路径）中解析 "Inno Setup <版本>" 的版本号
  function Get-InnoVersion([string]$Text) {
    if ($Text -match 'Inno Setup (\d+(?:\.\d+)*)') {
      $v = $Matches[1]
      # [version] 不接受单段（如路径目录名里只有主版本 "7"），补 .0 对齐
      if ($v -notmatch '\.') { $v = "$v.0" }
      try { return [version]$v } catch { return [version]'0.0' }
    }
    return [version]'0.0'
  }

  $candidates = New-Object System.Collections.Generic.List[object]
  $regBases = @(
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
    'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall'
  )
  foreach ($b in $regBases) {
    foreach ($entry in (Get-ChildItem "$b\Inno Setup*_is1" -ErrorAction SilentlyContinue)) {
      $prop = Get-ItemProperty $entry.PSPath -ErrorAction SilentlyContinue
      if ($prop -and $prop.InstallLocation) {
        $cand = Join-Path $prop.InstallLocation 'ISCC.exe'
        if (Test-Path $cand) {
          $candidates.Add([pscustomobject]@{
            Path    = $cand
            Version = (Get-InnoVersion "$($prop.DisplayName) $($prop.InstallLocation)")
          })
        }
      }
    }
  }
  $patterns = @(
    "$env:LOCALAPPDATA\Programs\Inno Setup*\ISCC.exe",
    'C:\Program Files (x86)\Inno Setup*\ISCC.exe',
    'C:\Program Files\Inno Setup*\ISCC.exe'
  )
  foreach ($p in $patterns) {
    foreach ($hit in (Get-ChildItem -Path $p -ErrorAction SilentlyContinue)) {
      $candidates.Add([pscustomobject]@{
        Path    = $hit.FullName
        Version = (Get-InnoVersion $hit.FullName)
      })
    }
  }

  $best = $candidates | Sort-Object -Property Version -Descending | Select-Object -First 1
  if (-not $best) { throw '未找到 Inno Setup (ISCC.exe)，请确认已安装' }
  return $best.Path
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
