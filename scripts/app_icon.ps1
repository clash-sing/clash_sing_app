<#
.SYNOPSIS
  Clash Sing 图标生成脚本：从源 logo 生成 Windows 安装器/应用图标

.DESCRIPTION
  用 ImageMagick 把源 PNG 转成多尺寸 .ico，并更新两处：
    - assets\desktop\logo.ico                       （安装器图标，setup.iss 的 SetupIconFile）
    - windows\runner\resources\app_icon.ico         （应用本体图标，Runner.rc 引用）
  两处使用同一份图标资源，保证安装包与装好后的应用图标一致。

  源图建议 >=256x256、带透明通道（32-bit ARGB）。生成尺寸：256/128/64/48/32/24/16。

.PARAMETER LogoSrc
  源 logo 的绝对路径。换源图时传入新路径，或修改默认值。

.EXAMPLE
  .\scripts\app_icon.ps1
  .\scripts\app_icon.ps1 -LogoSrc D:\path\to\logo.png

.NOTES
  首次运行若被 PowerShell 执行策略拦截：
    powershell -ExecutionPolicy Bypass -File scripts\app_icon.ps1
#>
param(
  [string]$LogoSrc = 'D:\projs_dg\docs\logo.png'
)

$ErrorActionPreference = 'Stop'

# 切到项目根（本脚本位于 scripts/ 下，上一级即项目根）
$repoRoot = Split-Path -Parent $PSScriptRoot
Set-Location $repoRoot

$logoIco = 'assets\desktop\logo.ico'
$appIco  = 'windows\runner\resources\app_icon.ico'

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

if (-not (Test-Path $LogoSrc)) { throw "源 logo 不存在: $LogoSrc" }

$magick = Find-Tool -DisplayName 'ImageMagick (magick.exe)' -Patterns @(
  'C:\Program Files\ImageMagick*\magick.exe',
  'C:\Program Files (x86)\ImageMagick*\magick.exe',
  "$env:LOCALAPPDATA\Programs\ImageMagick*\magick.exe"
)

Write-Host '== 生成多尺寸 logo.ico ==' -ForegroundColor Cyan
& $magick $LogoSrc -background none -define icon:auto-resize=256,128,64,48,32,24,16 $logoIco
if (-not (Test-Path $logoIco)) { throw 'logo.ico 生成失败' }
Copy-Item $logoIco $appIco -Force

Write-Host ''
Write-Host '== 生成 Android TV banner ==' -ForegroundColor Cyan
# ---- Android TV banner（320x180 xhdpi，Android TV 桌面横幅）----
$tvBannerDir = 'android\app\src\main\res\drawable-xhdpi'
New-Item -ItemType Directory -Force $tvBannerDir | Out-Null
& $magick -size 320x180 xc:"#1E6B52" `
  (Resolve-Path $LogoSrc) -resize 120x120 -gravity center -composite `
  "$tvBannerDir\tv_banner.png"
Write-Host "已生成 $tvBannerDir\tv_banner.png"

Write-Host ''
Write-Host '== 完成 ==' -ForegroundColor Green
Write-Host "  安装器图标: $logoIco"
Write-Host "  应用图标  : $appIco"
Write-Host "  TV banner : $tvBannerDir\tv_banner.png"
