# Clash Sing

中文 | [English](README.en.md)

sing-box 内核的开源代理客户端。粘贴订阅链接（Clash、sing-box、V2Ray），一键连接，随时切换节点。

- 安卓手机、平板、安卓电视与电视盒子用同一个 App，不用另装电视版；安卓 8.0 及以上
- Windows 10、11 另有安装包；可以给单个程序选代理或直连（用「系统代理」时，只对使用系统代理的程序有效）
- 没有账号，不用登录

[![Release](https://img.shields.io/github/v/release/clash-sing/clash_sing_app)](https://github.com/clash-sing/clash_sing_app/releases/latest)
[![License](https://img.shields.io/github/license/clash-sing/clash_sing_app)](LICENSE)
[![Telegram](https://img.shields.io/badge/Telegram-%E8%AE%A8%E8%AE%BA%E7%BE%A4-2CA5E0?logo=telegram)](https://t.me/clash_sing)

**[下载最新版本 →](https://github.com/clash-sing/clash_sing_app/releases/latest)**（选哪个安装包见[下载与安装](#下载与安装)） · 官网：[clashsing.com](https://clashsing.com)

好用的话给它点个 ⭐ Star，让更多人找到它。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/devices-zh-dark.webp">
  <img src="docs/screenshots/devices-zh-light.webp" alt="Clash Sing 2.5.0 的主页，都已连接：Windows、安卓手机、电视、平板">
</picture>

| 设备 | 系统要求 | 下载 | 教程 |
| :-- | :-- | :-- | :-- |
| Windows 电脑 | Windows 10、11（ARM 电脑要 Windows 11） | [下载](https://github.com/clash-sing/clash_sing_app/releases/latest) | [安装步骤](https://clashsing.com/docs/download/?os=windows#steps-windows) |
| 安卓手机、平板、电视 | 安卓 8.0 及以上 | [下载](https://github.com/clash-sing/clash_sing_app/releases/latest) | [安卓教程](https://clashsing.com/docs/android/) |

## 能做什么

- **导入订阅**：支持三种格式的订阅链接：Clash（YAML）、sing-box（JSON）、V2Ray 分享链接（标准 Base64 编码的链接列表，按标准用 `=` 补齐到 4 的倍数；不支持 URL-safe 写法，也不支持省略补齐；支持 vless、vmess、trojan、ss、hysteria2（含 hy2）、hysteria、tuic（v5）、anytls）。Clash 和 V2Ray 订阅导入时转成 sing-box 配置（分流使用 App 默认规则，不使用 Clash 订阅自带的规则）；订阅里个别配置有错或内核不支持的节点会自动跳过；安卓手机、平板与 Windows 在订阅条目里列出原因。单个分享链接（如 `vless://…`）不能直接导入。安卓手机、平板与 Windows 也能导入本地文件（json、yaml、yml、txt）；安卓 TV 可在「用手机添加订阅」页扫码，从同一局域网的手机发送订阅链接。
- **一键连接**：按系统提示授权（安卓在第一次连接时，Windows 在第一次启动时；Windows 升级后如果后台服务也要更新，连接时会再请求）；连接后，流量按所选模式经节点或直连。Windows 上可以选代理模式：「Tun 模式」接管整台电脑的流量，「系统代理」只管浏览器等遵守系统设置的程序。
- **切换节点**：在主页直接换节点（平板与桌面端主页直接列出节点），流量随即改走新节点。
- **自定义规则**：在安卓手机、平板与 Windows 上可添加全局或单个订阅的分流规则（按域名、域名后缀/关键字/正则、IP 网段、端口匹配；安卓上还可按应用包名，Windows 上还可按进程名、进程路径），指定直连、阻断或走代理；单个订阅的规则还可指定走该订阅里的哪个代理组。正连着时，添加后要点「重新连接」才生效。
- **断开即恢复直连**：断开后，App 移除虚拟网卡，设备回到直连上网；Windows 用「系统代理」时，还原成连接前的系统代理设置。
- **网络切换后自动恢复**：Wi-Fi 与移动数据互相切换、开关飞行模式之后，连接自动恢复，流量继续走节点。

## 下载与安装

在 [Releases 页面](https://github.com/clash-sing/clash_sing_app/releases/latest) 下载。每个版本附带以下安装包：

| 文件 | 适用设备 |
| :-- | :-- |
| `ClashSing-Android-<版本>-arm64-v8a.apk` | 推荐。大多数 64 位安卓手机与平板 |
| `ClashSing-Android-<版本>-armeabi-v7a.apk` | 32 位安卓设备 |
| `ClashSing-Android-<版本>-x86_64.apk` | x86_64 安卓设备，例如电脑上的安卓模拟器 |
| `ClashSing-Android-<版本>-universal.apk` | 含 arm64-v8a 与 x86_64，体积最大；32 位设备用 armeabi-v7a 包 |
| `ClashSing-Windows-<版本>-x64.exe` | Windows 安装包；功能与修复见各版本的发版说明 |

macOS、Linux、iOS 暂无安装包。

- **系统要求**：安卓 8.0 及以上；x64 的 Windows 10 或 11，或 arm64 的 Windows 11；macOS 13 及以上（安装包还没有发布）。
- **安卓平板**：用上表的安卓 APK（和手机是同一个安装包）。大屏上改用侧栏导航，主页直接列出节点，横屏时主页、订阅与设置分两栏显示。
- **安卓 TV 与电视盒子**：用上表的安卓 APK（和手机是同一个安装包）。App 识别出电视设备时，自动切换为按遥控器设计的电视界面。
- **arm64 的 Windows 11**：装 x64 安装包。App 界面以 x64 模拟运行，内核和系统服务是 arm64 原生的。
- **Windows 上下载或运行被拦**：Windows 安装包没有代码签名，Microsoft Defender SmartScreen 可能会拦两次。Edge 提示「很少有人下载」时，点这条下载的「…」→「保留」，再点「删除」右边的箭头 →「仍然保留」。下载完先按[怎么核对安装包](#怎么核对安装包)一节核对 SHA256。一致就运行；弹出「Windows 已保护你的电脑」时，点「更多信息」，再点「仍要运行」。不一致就不要运行，到上面的 Releases 页面重新下载。
- **升级**：安卓在「发现新版本」里点「更新」，App 下载安装包并打开系统的安装界面；第一次要允许 Clash Sing 安装应用。Windows 也点「更新」，下载好后在管理员确认里点「是」，App 关闭，装好后自动打开。v2.4.0 及更早的版本：下载新版，覆盖安装。订阅和规则会保留；安装时连接可能会断开。

## 怎么核对安装包

从 v2.3.0 起，每个版本附带 `SHA256SUMS` 文件，列出每个安装包的 SHA256。把安装包和 `SHA256SUMS` 放在同一个目录，文件名保持原样（被浏览器改过名的先改回原名），然后在电脑上核对：

- Windows（PowerShell）：运行 `(Get-FileHash .\<安装包文件名> -Algorithm SHA256).Hash`，把输出的值和 `SHA256SUMS` 里同名的那一行对照（大小写不同不影响）。
- macOS：运行 `shasum -a 256 --ignore-missing -c SHA256SUMS`，要安装的那个文件那一行显示 `OK` 就是一致。
- Linux：运行 `LC_ALL=C sha256sum --ignore-missing -c SHA256SUMS`，看法同上。

## 社区与反馈

- 使用问题：到 Telegram 群 [@clash_sing](https://t.me/clash_sing) 提问。
- 新版本与公告：看 Telegram 频道 [@clashsing](https://t.me/clashsing)。
- 新版本与公告也发在 X：[@clashsing](https://x.com/clashsing)。
- 已知问题：看[官网的已知问题页](https://clashsing.com/docs/known-issues/)。
- Bug 与功能建议：在 [Issues](https://github.com/clash-sing/clash_sing_app/issues) 按表单提交。请勿贴出订阅链接本身；日志和截图里的节点地址、出口 IP、含用户名的本机路径先遮掉。
- 不要在 issue 里写安全漏洞，怎么报告见 [SECURITY.md](SECURITY.md)。

## 致谢

Clash Sing 用到这些开源项目：

- [sing-box](https://github.com/SagerNet/sing-box)：代理内核
- [sing-box-for-android](https://github.com/SagerNet/sing-box-for-android)（SFA）：flutter_sing_box 里安卓端运行内核和 VPN 的服务代码改编自它
- [sing-geoip](https://github.com/SagerNet/sing-geoip)、[sing-geosite](https://github.com/SagerNet/sing-geosite)：分流用的 geoip-cn、geosite-cn 规则集
- [Flutter](https://github.com/flutter/flutter)：界面

内核封装是本组织的 [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box)（开源，GPL-3.0）。

## 友情链接

- [LINUX DO](https://linux.do)

## 隐私

- 没有账号，不用登录。
- App 和 flutter_sing_box 自己的代码里没有统计、遥测或崩溃上报。安卓版扫二维码用的是 Google ML Kit：它的使用统计不会发往 `firebaselogging.googleapis.com` 和 `firebaselogging-pa.googleapis.com`；ML Kit 每次加载扫码器时，仍会经 Google Play 服务记一条接口调用事件（结果码和耗时，不含扫到的内容），由 Google Play 服务上传给 Google，这一条 App 这边关不掉，见 [PRIVACY.md](PRIVACY.md#统计与上报)。
- App 自己会访问这些外部地址（ML Kit 的上报见上一条）：
  - 你填的订阅地址：添加、更新订阅时（含按更新周期自动更新，以及连接时先更新已过周期的订阅）。
  - 下载站 `dl.clashsing.com/version.json`：检查更新，读不到或内容不对时改查 `github.com` 上的发版页。启动时自动检查，同一天自动检查成功过就不再查；安卓手机、平板与 Windows 可以在设置里关（安卓 TV 没有这个开关）。（v2.5.0 起；v2.4.0 及更早只查 `github.com` 上的发版页，每次启动都检查）
  - 下载站 `dl.clashsing.com`：安卓和 Windows 上点「更新」后下载新版本的安装包（Windows 上还有核对它用的 `SHA256SUMS` 和签名），取不到或核对不上时改从 `github.com` 下载。（v2.5.0 起）
  - `api.ip.sb`、`ipinfo.io`、`ipapi.co`：安卓手机、平板与 Windows 的主页显示出口 IP，依次尝试，一个不通换下一个。
  - `testingcf.jsdelivr.net`：更新分流规则集（geoip-cn、geosite-cn）。
  - `www.gstatic.com/generate_204`：测节点延迟（安卓手机、平板与 Windows 可以在全局设置或单个订阅里换成别的地址）。
  - DNS：连接期间，规则模式下中国大陆的域名等、直连模式下所有域名，同时发给 `180.184.2.2`（字节跳动公共 DNS，明文 UDP）和系统 DNS 解析；全局模式下，中国大陆的域名等只有地址记录以外的查询（如 TXT、MX）这样发；订阅指定的 DNS 服务器写的是域名时，用 `223.5.5.5`（阿里 DNS）解析这个域名。以上按 Clash 订阅和分享链接订阅；sing-box 原生订阅的 DNS 与规则集按订阅自己的设置（App 读不了、改用模板重建的除外，见 [PRIVACY.md](PRIVACY.md)）。
- 检查更新请求下载站时（v2.5.0 起），本项目按天统计这类请求的数量，用来估计 App 的使用量；不保存 IP 或单条请求，见 [PRIVACY.md](PRIVACY.md#app-自己会访问的外部地址)。

完整说明见 [PRIVACY.md](PRIVACY.md)。

## 许可

本项目以 GPL-3.0 发布，全文见 [LICENSE](LICENSE)。

---

**免责声明**: 本工具仅供学习和研究使用，请在遵守当地法律法规的前提下使用。
