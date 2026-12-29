# 隐私说明

[English](#privacy)

适用版本：Clash Sing v2.4.0（安卓与 Windows）。

## 不用账号

Clash Sing 没有账号，不用登录。除了你点开的链接，App 只在检查更新和下载新版本时连接本项目的下载站（v2.4.0 之后的版本）。检查更新只读最新版本号，读不到或内容不对时改读 GitHub 上的发版页；安卓和 Windows 上点「更新」后，App 从下载站下载安装包（见下表）。

## 统计与上报

- App 和 [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box) 自己的代码里没有统计、遥测或崩溃上报。
- 检查更新请求下载站时（v2.4.0 之后的版本），本项目按天统计这类请求的数量，用来估计 App 的使用量；统计方法见「App 自己会访问的外部地址」一节表下的说明。
- 安卓版扫二维码用的是 Google ML Kit：
  - v2.3.0 起，App 关掉了 ML Kit 的使用统计上报：ML Kit 的使用统计不再发往 `firebaselogging.googleapis.com` 和 `firebaselogging-pa.googleapis.com`；扫码不受影响。
  - 有一条 App 这边关不掉：ML Kit 每次加载扫码器时，经 Google Play 服务记一条接口调用事件，事件里有结果码和耗时，没有扫到的内容；由 Google Play 服务上传给 Google。
  - v2.2.0 及更早的版本：按 [Google 的说明](https://developers.google.com/ml-kit/android-data-disclosure)，ML Kit 向 Google 上报诊断与使用统计（设备厂商与型号、系统版本、App 包名与版本、延迟等性能指标、事件类型如功能初始化与识别），上报地址是 `firebaselogging.googleapis.com` 和 `firebaselogging-pa.googleapis.com`。

## 存在你设备上的数据

- 订阅地址、订阅内容、节点、规则和设置存在你的设备上（SQLite 数据库、配置文件和 MMKV）。订阅地址里常带你的订阅令牌；订阅内容和 App 生成的配置文件里有节点地址和连接凭据（如 UUID、密码）。
- 使用 Clash 订阅和分享链接订阅时，内核还写一个缓存文件 `cache.db`，存着你在各节点分组里选中的节点，以及 fakeip 对应的域名（也就是你访问过的部分域名）；断开连接后这个文件仍保留。Windows 上它在 `%LocalAppData%\com.clashsing\clash_sing_app`，安卓上在 App 的外部存储目录。用 sing-box 原生订阅时也写这个文件，存着选中的节点和切换的模式；fakeip 对应的域名和 DNS 查询结果只在订阅开了对应的设置时才存。v2.4.0 及更早的版本在 Windows 上，原生订阅开了 `cache_file` 才写。
- 安卓：卸载 App 或在系统设置里清除 App 数据，会删除设备上的这些数据。App 没有关闭安卓的系统备份；你开着 Google 备份时，这些数据可能会随备份存进你的 Google 账号，卸载 App 不会删掉已有的备份。
- Windows：内核的输出写在 `%LocalAppData%\com.clashsing\clash_sing_app\.helper-sing-box.log`（超过 10 MB 时只留最后 2 MB）。内核每次退出时，后台服务把内核最后 4096 字节的输出追加到同一目录的 `.helper.log`（这个文件同样以 10 MB 为上限）。这两个日志文件里可能有你访问过的域名：在默认设置下，Clash 订阅和分享链接订阅的日志里有，sing-box 原生订阅看订阅自己的日志设置。
- Windows「系统代理」模式（v2.4.0 之后的版本）：打开系统代理前，App 把 Windows 原来的代理设置（开关、代理地址和例外）记在设备上，断开时或连接中改选「Tun 模式」时写回（没断开就重启电脑的，下次打开 App 时写回），然后删掉这份记录；那时系统代理开着、地址已改成别的，就不写回，只删记录。
- Windows 卸载：安装程序停止并删除后台服务，删除 `%ProgramData%\ClashSing`，并删除系统盘 `Users` 目录下各个用户的 `%LocalAppData%\com.clashsing`（含上面两个日志文件、内核缓存文件、订阅配置文件和全局设置）和 `%APPDATA%\com.clashsing`（订阅数据库，含订阅地址、单个订阅的设置和你加的规则；v2.4.0 及更早的版本不删这个文件夹）。下面这些卸载不会删除；要彻底清除，手动删掉：
  - `%LocalAppData%` 不在 `<系统盘>\Users\<用户文件夹>\AppData\Local` 的用户（例如用户目录在别的盘，或 `%LocalAppData%` 被重定向），那个用户的 `%LocalAppData%\com.clashsing`，其中有上面两个日志文件、内核缓存文件、订阅配置文件 `clash_sing_app\profiles\*.json`（含节点地址和凭据）和 App 的全局设置；`%APPDATA%` 不在 `<系统盘>\Users\<用户文件夹>\AppData\Roaming` 的用户也一样，那个用户的 `%APPDATA%\com.clashsing`，其中有订阅数据库；
  - 开机自启项：运行卸载程序的账户，卸载时会删掉它的开机自启项（v2.4.0 及更早的版本不删）；其他开着「开机自启」的账户，注册表 `HKEY_CURRENT_USER\SOFTWARE\Microsoft\Windows\CurrentVersion\Run` 下的值 `ClashSing`；
  - 系统代理设置：在「系统代理」模式下连着时卸载，或在这个模式下连着、开着「退出时保持代理开启」退出后再卸载，卸载程序会关掉 App 打开的系统代理，但 App 写的代理地址 `ProxyServer` 和例外 `ProxyOverride` 仍留在注册表 `HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Internet Settings` 下，连接前的设置不会恢复。先断开再卸载的，断开时 App 已经写回连接前的设置（断开时系统代理开着、地址已改成别的除外；v2.4.0 及更早的版本断开时只关掉系统代理，地址和例外也会留下）。下面三种情况不会关，Windows 的系统代理会一直开着，浏览器会上不了网：卸载的是 v2.4.0 或更早的版本；运行卸载程序的账户不是打开系统代理的那个账户；连着时只改了系统代理的例外。这时到 Windows 设置的「网络和 Internet」→「代理」里，把手动设置的代理服务器关掉；
  - `%ProgramData%\ClashSing`：有时不会完全删除，会留下 `bin\clash_sing_helper.exe`；清理中途失败时（例如文件被占用），`bin` 里的其他文件也可能留下。
- 安卓手机「分应用代理」：打开这个页面时，App 读取有启动图标的应用的名称、包名、首次安装时间和是否系统应用；图标在列表滚到那一行时读取。界面只用名称、包名和图标来显示和搜索。App 保存分应用代理的方式（关闭、白名单或黑名单）和白名单、黑名单各一份包名列表。App 不把这些信息发出设备；保存的设置可能随系统备份上传，见上文「安卓」一条。App 声明了 `QUERY_ALL_PACKAGES` 权限。
- 安卓「安装未知应用」（v2.4.0 之后的版本）：App 声明了 `REQUEST_INSTALL_PACKAGES` 权限，只用来安装 Clash Sing 自己的新版本。这个权限默认是关的，你在系统设置里打开才生效；每次安装都要你在系统的安装界面确认。不想给，可以到下载页下载安装包，再手动安装。

## App 自己会访问的外部地址

下表按 Clash 订阅和分享链接订阅写。sing-box 原生订阅自带 DNS、分流规则和规则集地址，订阅开了 NTP 时还有时间服务器，内核按订阅去连。自动选择节点的组例外：测试地址用 App 设置里的那个（见下表 `generate_204` 一行），不用订阅里写的。原生订阅的配置 App 读不了时，App 可能改用自带的模板重建配置：节点、节点分组和部分 DNS 设置取自订阅，其余取自模板。这类订阅的 DNS 查询发往哪里、请求走不走节点，可能和下表及下文不同。本文其余地方说的 sing-box 原生订阅，指 App 能直接读取的原生订阅。Clash 订阅的 `dns` 段里只用 `nameserver-policy`：它列出的域名用它指定的 DNS 服务器解析；以 `+.`、`*.` 或 `.` 开头的条目，节点服务器地址里含有这个域名时，也用这个 DNS 服务器解析。每条只用第一个服务器；`nameserver`、`fallback` 不用。其余域名照 App 默认的 DNS 规则处理，和订阅没有 `dns` 段时一样。

| 地址 | 用途 | 什么时候 |
| :-- | :-- | :-- |
| 你填的订阅地址 | 下载订阅。默认的 User-Agent 请求头是 `sing-box/<内核版本> mihomo/1.19.32 v2ray/5.22.0`，不含设备型号或系统信息；安卓手机与 Windows 可以在全局设置或单个订阅里改成别的，安卓 TV 用默认值 | 添加、手动更新订阅时；按订阅的更新周期自动更新时；连接时，选中的订阅已过更新周期的先更新（最多等 8 秒，没更新完就用旧配置连接）。安卓 TV 在「用手机添加订阅」页面加的订阅，更新周期是 24 小时，电视上不能改；用 v2.3.1 及更早版本加的没有更新周期，只在你手动更新时再下载；v2.4.0 之后的版本启动时给它们补成 24 小时 |
| `https://dl.clashsing.com/version.json`（本项目下载站；读不到或内容不对时改查 `https://github.com/clash-sing/clash_sing_app/releases/latest`。v2.4.0 及更早的版本只查 GitHub，其中 v2.0.0～v2.2.0 查 `https://github.com/clash-sing/clash-sing/releases/latest`） | 检查更新：只读最新版本号。请求下载站时 User-Agent 请求头是 `ClashSing/<App 版本> (<平台>)`，平台是 `android`、`android-tv`、`windows` 这类，不含设备型号、系统版本或任何标识，地址不带参数；请求 GitHub 时只读跳转里的版本号，不调用 GitHub API | 自动检查：App 启动时检查，同一天（按设备的日期）自动检查成功过就不再查；安卓手机与 Windows 可以在设置里关掉「自动检查更新」，安卓 TV 的设置里没有这个开关。手动检查：安卓手机与 Windows 在设置里手动检查时，每次都查。v2.4.0 及更早：每次启动都检查 |
| `https://dl.clashsing.com`（本项目的下载站；安装包，或 Windows 上要读的 `SHA256SUMS` 和它的签名，从这里取不到或核对不上时，改从 `https://github.com/clash-sing/clash_sing_app/releases` 下载，GitHub 会转到 `https://release-assets.githubusercontent.com`） | 安卓和 Windows：在 App 内更新。先读 `manifest.json`（各安装包的大小、SHA256 和下载地址），Windows 上再读这一版的 `SHA256SUMS` 和它的签名，然后下载和设备架构对应的安装包。User-Agent 请求头和检查更新时一样，请求下载站的地址不带参数；GitHub 转向的地址带 GitHub 生成的临时下载参数，App 不往里加内容。安装包放在 App 的缓存目录，已经是最新版本时，下一次检查更新会删掉它 | 只在你点「更新」后；v2.4.0 及更早的版本没有 |
| `https://api.ip.sb/geoip`、`https://ipinfo.io/json`、`https://ipapi.co/json` | 安卓手机与 Windows 的首页显示出口 IP，依次尝试，一个不通换下一个。点首页的出口 IP 可以遮住它（显示「已隐藏」），只影响显示，照样查询 | 每次启动 App 后，首页第一次显示出口 IP 时（加了订阅后才显示，没连接时也查）；点刷新时；连接状态变为已连接或已停止时（含连接失败）；连接中换了节点时，包括自动选择节点的组自己换节点；连接中切换出站模式（规则、全局、直连）时（v2.4.0 之后的版本）。换节点或切换模式时 App 在后台的，等回到前台再查（v2.4.0 及更早的 Windows 版，窗口收在托盘里时会马上查）。失败后隔 5、15、45 秒各重试一次 |
| `https://testingcf.jsdelivr.net`（SagerNet 的 `geoip-cn`、`geosite-cn` 规则集） | 更新分流规则集 | 连接后由内核在后台更新（默认每天一次）；第一次连接用 App 自带的规则集 |
| `https://www.gstatic.com/generate_204`（安卓手机与 Windows 可以在全局设置或单个订阅里换成别的地址，测速和自动选择节点都用它；填的地址不是 `https://` 开头时，手动选择节点的组可能仍用 `generate_204`） | 测节点延迟、自动选择节点 | 你测速时；自动选择节点的组，连上后马上测，之后定时测 |
| `180.184.2.2`（字节跳动公共 DNS，明文 UDP 53 端口） | 和系统 DNS 同时查询，用先回来的结果：规则模式下查中国大陆的域名等；全局模式下只用于这些域名地址记录以外的查询（如 TXT、MX）；直连模式下查所有域名 | 连接期间解析这些域名时 |
| `223.5.5.5`（阿里 DNS，DoH） | 订阅指定的 DNS 服务器写的是域名时，用它解析那个域名 | 只在这类订阅下 |

检查更新、下载新版本、出口 IP 查询、规则集下载请求的是上表的固定地址，不带订阅或节点信息。v2.4.0 及更早的版本把出口 IP 查询的结果打印到调试输出（安卓上进系统日志 logcat），不写进文件，也不发出设备；之后的版本不打印。

官网 `clashsing.com` 和下载站 `dl.clashsing.com` 由 Cloudflare 托管。本项目没有开启 Cloudflare 的原始请求日志，只读 Cloudflare 提供的抽样汇总统计：按天、请求的网址路径、User-Agent、国家或地区、请求方法和响应状态统计请求数；其中 `version.json` 的请求数用来估计 App 的使用量；不保存 IP 或单条请求。Cloudflare 自己处理哪些数据，按 [Cloudflare 的隐私政策](https://www.cloudflare.com/privacypolicy/)。

另有设置页和订阅里的链接（sing-box 官网与仓库、本项目仓库、订阅自带的主页、官网下载页、Releases 页），只在你点击时打开。安卓上，链接交给设备的浏览器打开（浏览器支持时，显示成 App 上层弹出的浏览器页面），请求由浏览器发出；设备上没有浏览器时（电视上常见），链接在 App 内置的网页窗口里打开，请求由 App 发出，连接期间和 App 自己的请求走法相同（见下文「这些请求走不走节点」）。Windows 上，链接用系统默认浏览器打开。

### 这些请求走不走节点

- 没有连接时，订阅下载、检查更新、下载新版本、出口 IP 查询直接发出。对方（例如三家出口 IP 查询服务）会看到你的真实 IP。
- 安卓连接后（默认是规则模式）：
  - Clash 订阅和分享链接订阅：App 自己的请求也进入 VPN，按当前模式走。规则模式下中国大陆的域名与 IP、私有网段（局域网）IP 直连，其余经节点；全局模式下私有网段 IP 直连（用 v2.3.1 及更早版本生成的配置未更新前仍经节点），其余全部经节点；直连模式全部直连。你加的规则在三种模式下都先于模式生效，会改变走向。切换的模式下次连接沿用。
  - sing-box 原生订阅：App 自己的请求进不进 VPN，看订阅的 `tun` 设置；订阅没有 `tun` 入口、`auto_route` 关着、只把部分网段交给 VPN，或排除了某些网段时，出口 IP 查询等请求可能直接发出，对方会看到你的真实 IP。进入 VPN 的请求按订阅自己的分流规则走；订阅里没写模式对应的规则时，只有规则模式可选。切换的模式下次连接沿用。你加的规则插在订阅第一条嗅探（`sniff`）规则之后；订阅里没有嗅探规则时，插在最前。
- Windows 连接后，用 Clash 订阅或分享链接订阅时：代理模式选「系统代理」，App 自己的订阅下载、检查更新和下载新版本不经过系统代理，直接发出，对方看到你的真实 IP；出口 IP 查询经过代理，和浏览器一样按当前的规则、全局或直连模式走（v2.4.0 及更早的版本也直接发出，首页显示的是你的真实 IP）。选「Tun 模式」，App 自己的这些请求都进入隧道，按当前的规则、全局或直连模式走。你加的规则在两种代理模式下都先于规则、全局或直连模式生效：选「系统代理」时会改变出口 IP 查询的走向，选「Tun 模式」时会改变全部这些请求的走向。用 sing-box 原生订阅时，选「系统代理」的出口 IP 查询同样经过代理，按订阅自己的分流规则走（v2.4.0 及更早的版本直接发出）。切换的模式下次连接沿用（v2.4.0 及更早的版本用 sing-box 原生订阅时，订阅开了 `cache_file` 才沿用）。

## 本机与局域网

- 连接期间，内核在本机开端口（安卓与 Windows 都有）：
  - 控制接口（Clash API），默认 `127.0.0.1:9090`，没有设密码；所有类型的订阅都有；
  - 代理入口：Clash 订阅和分享链接订阅都有，默认 `127.0.0.1:8890`；sing-box 原生订阅只在订阅里写了这类入口时有，端口同样用设置里的值。Windows 可以在设置的「系统代理端口」里改。
  - Windows 上端口被占用时自动换一个。
- Windows 另有后台服务的控制接口，监听 `127.0.0.1` 的随机端口，不要求凭据。
- 影响：本机的其他程序能通过这些端口读到当前连接（含访问的域名）和节点名，能切换节点，能使用代理；Windows 上还能经后台服务启停代理。只在设备上装你信任的程序。
- 安卓上，sing-box 原生订阅自带的入口（代理入口和其他类型的入口）按订阅里写的地址监听。订阅写的是所有网络接口（如 `0.0.0.0`）时，同一网络里的设备也能连上这些入口；入口没设用户名和密码时，它们能用你的代理。只用你信任的订阅。
- 安卓 TV：打开「用手机添加订阅」页面时，App 开一个网页服务（监听设备所有 IPv4 网络接口的随机端口，明文 HTTP，不验证提交者），供同一网络里的手机提交订阅地址。这段时间同一网络里的设备都能打开这个页面提交地址，订阅地址在局域网里明文传输。只在你信任的家庭网络里用。收到第一个有效的订阅地址后，导入结束时网页服务停止；没有收到时，打开页面 5 分钟后停止；离开页面时停止。超时或导入失败后点「重试」，页面重新等手机提交时，网页服务会再打开，停止的规则相同，5 分钟从点「重试」时重新算。

## 联系

- 对本说明有疑问：到 [Issues](https://github.com/clash-sing/clash_sing_app/issues) 提问。
- 安全漏洞：不要发 issue，见 [SECURITY.md](SECURITY.md)。

---

# Privacy

[中文](#隐私说明)

Applies to: Clash Sing v2.4.0 (Android and Windows).

## No account

Clash Sing has no account and no sign-in. Apart from links you open, the app connects to this project's download site only to check for updates and to download a new version (versions after v2.4.0). The update check reads only the latest version number; if it cannot be read or its content is not valid, the app reads the release page on GitHub instead. On Android and Windows, after you tap "Update", the app downloads the installer from the download site (see the table below).

## Analytics and reporting

- The code of the app and of [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box) has no analytics, telemetry, or crash reporting.
- When the app checks the download site for updates (versions after v2.4.0), this project counts these requests per day to estimate how widely the app is used; see the note below the table in "Outside addresses the app connects to".
- The Android build uses Google ML Kit to scan QR codes:
  - From v2.3.0, the app turns off ML Kit's usage statistics: they are no longer sent to `firebaselogging.googleapis.com` or `firebaselogging-pa.googleapis.com`. Scanning is not affected.
  - One report cannot be turned off from the app: each time ML Kit loads the scanner, it logs one API call event through Google Play services; the event has the result code and the time taken, and none of the scanned content. Google Play services uploads it to Google.
  - v2.2.0 and earlier: according to [Google's disclosure](https://developers.google.com/ml-kit/android-data-disclosure), ML Kit sends diagnostics and usage statistics to Google (device manufacturer and model, OS version, app package name and version, performance metrics such as latency, and event types such as feature initialization and detection) to `firebaselogging.googleapis.com` and `firebaselogging-pa.googleapis.com`.

## Data stored on your device

- Subscription URLs, subscription content, nodes, rules, and settings are stored on your device (an SQLite database, config files, and MMKV). A subscription URL often contains your subscription token; the subscription content and the config files the app generates contain node addresses and connection credentials (such as UUIDs and passwords).
- With Clash subscriptions and share-link subscriptions, the core also writes a cache file, `cache.db`, which stores the node you selected in each node group and the domains mapped to fake IPs (that is, some of the domains you visited); the file stays after you disconnect. On Windows it is in `%LocalAppData%\com.clashsing\clash_sing_app`; on Android it is in the app's external storage folder. With a native sing-box subscription, the core also writes this file, which stores the selected nodes and the mode you switched to; the domains mapped to fake IPs and the DNS results are stored only if the subscription turns on those settings. In v2.4.0 and earlier on Windows, the file is written for a native subscription only if it turns on `cache_file`.
- Android: uninstalling the app, or clearing its data in system settings, deletes this data from the device. The app does not turn off Android system backup; if Google backup is on, this data may be saved to your Google account with the backup, and uninstalling the app does not delete an existing backup.
- Windows: the core's output is written to `%LocalAppData%\com.clashsing\clash_sing_app\.helper-sing-box.log` (when it grows past 10 MB, only the last 2 MB are kept). Each time the core exits, the background service appends the last 4096 bytes of the core's output to `.helper.log` in the same folder (this file is also capped at 10 MB). These two log files may contain the domains you visited: at the default settings, they do for Clash subscriptions and share-link subscriptions, and for a native sing-box subscription it depends on the subscription's own log settings.
- Windows, "System Proxy" mode (versions after v2.4.0): before turning on the system proxy, the app saves the original Windows proxy settings (the switch, the proxy address, and the exceptions) on the device; when you disconnect, or switch to "Tun Mode" while connected, it writes them back (if you restart the computer without disconnecting, it does so the next time you open the app) and then deletes the saved copy; if the system proxy is then on and set to another address, it only deletes the saved copy.
- Windows uninstall: the uninstaller stops and removes the background service, deletes `%ProgramData%\ClashSing`, and deletes two folders for every user under the `Users` folder on the system drive: `%LocalAppData%\com.clashsing` (including the two log files above, the core's cache file, the subscription config files, and the global settings) and `%APPDATA%\com.clashsing` (the subscription database, including subscription URLs, per-subscription settings, and the rules you added; v2.4.0 and earlier do not delete this folder). The uninstaller does not delete the items below; to remove everything, delete them by hand:
  - for a user whose `%LocalAppData%` is not `<system drive>\Users\<user folder>\AppData\Local` (for example, the profile is on another drive, or `%LocalAppData%` is redirected), that user's `%LocalAppData%\com.clashsing`, which contains the two log files above, the core's cache file, the subscription config files `clash_sing_app\profiles\*.json` (including node addresses and credentials), and the app's global settings; likewise, for a user whose `%APPDATA%` is not `<system drive>\Users\<user folder>\AppData\Roaming`, that user's `%APPDATA%\com.clashsing`, which contains the subscription database;
  - the start-at-login entry: the uninstaller deletes it for the account that runs the uninstaller (v2.4.0 and earlier do not delete it); for other accounts that have "Launch at Startup" turned on, the value `ClashSing` under the registry key `HKEY_CURRENT_USER\SOFTWARE\Microsoft\Windows\CurrentVersion\Run`;
  - the system proxy setting: if you uninstall while connected in "System Proxy" mode, or after exiting while connected in this mode with "Keep proxy on when exiting" turned on, the uninstaller turns off the system proxy that the app turned on, but the proxy address `ProxyServer` and the exceptions `ProxyOverride` written by the app stay under the registry key `HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Internet Settings`, and the settings from before the connection are not restored. If you disconnect before uninstalling, the app has already restored the settings from before the connection when it disconnected (except when the system proxy was then on and set to another address; v2.4.0 and earlier only turn off the system proxy when disconnecting, so the address and the exceptions also stay). In three cases the proxy is not turned off, so the Windows system proxy stays on and browsers cannot load pages: you uninstall v2.4.0 or earlier, the account that runs the uninstaller is not the account that turned on the system proxy, or you changed only the proxy exceptions while connected. In these cases, turn off the manual proxy server under "Network & internet" > "Proxy" in Windows Settings;
  - `%ProgramData%\ClashSing`: it is sometimes not fully removed, and `bin\clash_sing_helper.exe` is left behind. If the cleanup fails partway (for example, a file is in use), other files in `bin` can be left behind too.
- Android phones, "Split tunneling": when you open this page, the app reads the name, package name, first install time, and system-app flag of each app that has a launcher icon; each app's icon is read when the list scrolls to it. The interface uses only the name, package name, and icon, to show and search the list. The app saves the split tunneling mode (off, allowlist, or blocklist) and one package name list each for the allowlist and the blocklist. The app does not send this information off the device; the saved settings may be uploaded with system backup, see the "Android" item above. The app declares the `QUERY_ALL_PACKAGES` permission.
- Android, "Install unknown apps" (versions after v2.4.0): the app declares the `REQUEST_INSTALL_PACKAGES` permission and uses it only to install new versions of Clash Sing itself. The permission is off by default and takes effect only after you turn it on in system settings; you confirm every install on the system's install screen. If you would rather not allow it, download the installer from the download page and install it yourself.

## Outside addresses the app connects to

This table is for Clash subscriptions and share-link subscriptions. A native sing-box subscription brings its own DNS, routing rules, and rule set URLs, plus time servers when the subscription turns on NTP, and the core connects to those. Auto-select groups are an exception: they are tested with the URL set in the app (see the `generate_204` row below), not the one in the subscription. If the app cannot read a native subscription's config, the app may rebuild the config from its built-in template: the nodes, node groups, and part of the DNS settings come from the subscription, and the rest from the template. For such a subscription, where DNS queries go and whether requests go through a node may differ from the table below and from the rest of this document. Elsewhere in this document, a native sing-box subscription means one that the app can read directly. In a Clash subscription's `dns` section, only `nameserver-policy` is used: the domains it lists are resolved with the DNS server it names; for entries that start with `+.`, `*.`, or `.`, a node server address that contains that domain is also resolved with that DNS server. Only the first server in each entry is used; `nameserver` and `fallback` are not used. All other domains follow the app's default DNS rules, the same as when the subscription has no `dns` section.

| Address | Purpose | When |
| :-- | :-- | :-- |
| The subscription URL you enter | Download the subscription. The default User-Agent header is `sing-box/<core version> mihomo/1.19.32 v2ray/5.22.0`, with no device model or OS information; on Android phones and Windows you can change it in global settings or for a single subscription; Android TV uses the default | When you add or manually update a subscription; on the subscription's automatic update interval; when you connect and the selected subscription is past its update interval, it is updated first (the app waits up to 8 seconds, then connects with the old config if the update has not finished). Subscriptions added on Android TV on the "Add from phone" page have an update interval of 24 hours, which cannot be changed on the TV; those added with v2.3.1 or earlier have no update interval and are downloaded again only when you update them by hand; versions after v2.4.0 set it to 24 hours when the app starts |
| `https://dl.clashsing.com/version.json` (this project's download site; if it cannot be read or its content is not valid, the app checks `https://github.com/clash-sing/clash_sing_app/releases/latest` instead. v2.4.0 and earlier check GitHub only, and v2.0.0 through v2.2.0 check `https://github.com/clash-sing/clash-sing/releases/latest`) | Check for updates: reads only the latest version number. Requests to the download site send the User-Agent header `ClashSing/<app version> (<platform>)`, where the platform is a value such as `android`, `android-tv`, or `windows`, with no device model, OS version, or identifier, and the URL has no parameters; requests to GitHub read only the version number from the redirect, no GitHub API call | Automatic check: on launch, skipped if an automatic check already succeeded on the same day (by the device's date); on Android phones and Windows you can turn off "Auto-check for Updates" in Settings, and Android TV has no such setting. Manual check: every time you check manually in Settings on Android phones and Windows. v2.4.0 and earlier: on every launch |
| `https://dl.clashsing.com` (this project's download site; if the installer, or on Windows `SHA256SUMS` and its signature, cannot be downloaded from here or do not pass the check, the app gets them from `https://github.com/clash-sing/clash_sing_app/releases` instead, which redirects to `https://release-assets.githubusercontent.com`) | Android and Windows: update inside the app. The app reads `manifest.json` (the size, SHA256, and download URL of each installer); on Windows it also reads `SHA256SUMS` for that version and its signature; then it downloads the installer for the device's architecture. The User-Agent header is the same as for the update check, and the download site URL has no parameters; the URL GitHub redirects to carries temporary download parameters generated by GitHub, and the app adds nothing to them. The installer is kept in the app's cache directory; once the app is on the latest version, the next update check deletes it | Only after you tap "Update"; not in v2.4.0 and earlier |
| `https://api.ip.sb/geoip`, `https://ipinfo.io/json`, `https://ipapi.co/json` | Show your exit IP on the home screen on Android phones and Windows, tried in turn until one responds. Tap the exit IP on the home screen to hide it (it then shows "Hidden"); this changes only the display, and the lookup still runs | The first time the home screen shows the exit IP after the app starts (shown once you have a subscription, also when not connected); when you tap refresh; when the connection state becomes connected or stopped (including a failed connection); when the current node changes while connected, including when an auto-select group switches by itself; when you switch the outbound mode (Rule, Global, or Direct) while connected (versions after v2.4.0). If the app is in the background when the node or the mode changes, the lookup waits until you return to it (on Windows in v2.4.0 and earlier, the lookup runs right away while the window is hidden to the tray). On failure, retried after 5, 15, and 45 seconds |
| `https://testingcf.jsdelivr.net` (SagerNet's `geoip-cn` and `geosite-cn` rule sets) | Update the routing rule sets | While connected, the core updates them in the background (once a day by default); the first connection uses the rule sets bundled with the app |
| `https://www.gstatic.com/generate_204` (on Android phones and Windows you can set a different URL in global settings or for a single subscription; it is used for speed tests and for auto-select groups. If the URL does not start with `https://`, manual-select groups may still be tested with `generate_204`) | Test node latency and pick nodes automatically | When you run a speed test; for auto-select groups, right after connecting and then on a timer |
| `180.184.2.2` (ByteDance public DNS, plain UDP port 53) | Queried together with the system DNS, and the first answer is used: in Rule mode for mainland China domains and a few others; in Global mode only for those domains' queries other than address records (such as TXT or MX); in Direct mode for all domains | While connected, when resolving those domains |
| `223.5.5.5` (Alibaba DNS, DoH) | When a subscription names a DNS server by domain name, resolve that name | Only for such subscriptions |

The update check, downloads of a new version, the exit-IP lookups, and the rule set downloads request the fixed addresses above and carry no subscription or node information. v2.4.0 and earlier print the exit-IP lookup results to the debug output (on Android, the system log, logcat), and do not write them to a file or send them off the device; later versions do not print them.

The website `clashsing.com` and the download site `dl.clashsing.com` are hosted on Cloudflare. This project has not turned on Cloudflare's raw request logs and reads only the sampled, aggregated statistics that Cloudflare provides: daily counts of requests by requested URL path, User-Agent, country or region, request method, and response status; the counts for `version.json` are used to estimate how widely the app is used. This project does not store IP addresses or individual requests. What Cloudflare itself does with the data is governed by [Cloudflare's privacy policy](https://www.cloudflare.com/privacypolicy/).

Links in Settings and in subscriptions (the sing-box website and repository, this project's repository, a subscription's home page, the website's download page, the Releases page) open only when you tap them. On Android, the link is handed to the device's browser (shown as a browser page over the app when the browser supports it), and the browser makes the request. If the device has no browser (common on TVs), the link opens in a web view inside the app, and the app makes the request; while connected, that request is handled the same way as the app's own requests (see "Do these requests go through a node?" below). On Windows, the link opens in your default browser.

### Do these requests go through a node?

- When not connected, subscription downloads, the update check, downloads of a new version, and the exit-IP lookups go out directly. The other side (for example, the three exit-IP services) sees your real IP.
- On Android, while connected (Rule mode by default):
  - Clash subscriptions and share-link subscriptions: the app's own requests also enter the VPN and follow the current mode. In Rule mode, mainland China domains and IPs, and private (local network) IPs, go direct and the rest go through the node; in Global mode private IPs go direct (configs generated with v2.3.1 or earlier still send them through the node until the subscription is updated) and everything else goes through the node; in Direct mode everything goes direct. Rules you add take effect before the mode in all three modes and change this. The next connection keeps the mode you switched to.
  - Native sing-box subscriptions: whether the app's own requests enter the VPN depends on the subscription's `tun` settings; if the subscription has no `tun` inbound, has `auto_route` off, routes only some address ranges into the VPN, or excludes some address ranges, requests such as the exit-IP lookups may go out directly, and the other side sees your real IP. Requests that enter the VPN follow the subscription's own routing rules; if the subscription has no rules for the modes, only Rule mode is available. The next connection keeps the mode you switched to. Rules you add are inserted after the subscription's first `sniff` rule, or at the top if the subscription has no `sniff` rule.
- On Windows, while connected with a Clash or share-link subscription: with "System Proxy", the app's own subscription downloads, update check, and downloads of a new version do not use the system proxy and go out directly, so the other side sees your real IP; the exit-IP lookups go through the proxy and, like a browser, follow the current Rule, Global, or Direct mode (in v2.4.0 and earlier they also go out directly, and the home screen shows your real IP). With "Tun Mode", all of these requests enter the tunnel and follow the current Rule, Global, or Direct mode. Rules you add take effect before the Rule, Global, or Direct mode in both proxy modes: with "System Proxy" they change how the exit-IP lookups are routed, and with "Tun Mode" they change how all of these requests are routed. With a native sing-box subscription, exit-IP lookups under "System Proxy" also go through the proxy and follow the subscription's own routing rules (in v2.4.0 and earlier they go out directly). The next connection keeps the mode you switched to (in v2.4.0 and earlier with a native sing-box subscription, only if the subscription turns on `cache_file`).

## Local machine and local network

- While connected, the core opens ports on the local machine (on both Android and Windows):
  - the control interface (Clash API), `127.0.0.1:9090` by default, with no password, for every type of subscription;
  - the proxy inbound: always for Clash subscriptions and share-link subscriptions, `127.0.0.1:8890` by default; for a native sing-box subscription only when the subscription defines this kind of inbound, and the port is still the one in Settings. On Windows you can change it with "System Proxy Port" in Settings.
  - On Windows, if a port is in use, another one is picked automatically.
- On Windows, the background service also has a control interface on a random port on `127.0.0.1`, with no credentials required.
- Effect: other programs on the same device can use these ports to read current connections (including the domains you visit) and node names, switch nodes, and use the proxy; on Windows they can also start or stop the proxy through the background service. Only install programs you trust on the device.
- On Android, the inbounds defined in a native sing-box subscription (the proxy inbound and inbounds of other types) listen on the addresses the subscription sets. If the subscription sets all network interfaces (such as `0.0.0.0`), devices on the same network can also connect to these inbounds; if an inbound has no username and password, they can use your proxy. Only use subscriptions you trust.
- Android TV: while the "Add from phone" page is open, the app runs a web service (on a random port on all of the device's IPv4 network interfaces, plain HTTP, no check on who submits) so a phone on the same network can submit a subscription URL. During that time any device on the same network can open the page and submit a URL, and the subscription URL travels in plain text on the local network. Use it only on a home network you trust. After the first valid subscription URL is received, the web service stops when the import finishes; if none is received, it stops 5 minutes after the page was opened; it also stops when you leave the page. If you choose "Retry" after a timeout or a failed import and the page waits for a phone again, the web service opens again and stops under the same rules, with the 5 minutes counted from when you choose "Retry".

## Contact

- Questions about this document: ask in [Issues](https://github.com/clash-sing/clash_sing_app/issues).
- Security vulnerabilities: do not open an issue; see [SECURITY.md](SECURITY.md).
