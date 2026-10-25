# Changelog

## [2.0.6] - 2026-10-26

本次为小版本更新，聚焦 **Windows 端运行稳定性**：随内核封装 flutter_sing_box 3.0.2 修复系统服务崩溃后界面状态失真、服务自愈重启后请求持续失败、内核进程残留占用端口与 TUN 网卡等问题；应用内部完成 Riverpod → flutter_bloc 状态管理迁移（对外行为不变）。

### 🐛 问题修复

#### 💻 Windows 稳定性（随内核封装 3.0.2）

- 新增系统服务运行守护：代理运行期间周期探测服务状态，sing-box 内核意外停止或 Clash Service 服务崩溃时，界面立即恢复「已停止」并提示原因（此前服务崩溃后界面会永远停留在「已连接」的假状态）；应用自身的启停操作不会被误判为崩溃
- 修复系统服务自愈重启后所有控制请求持续「连接拒绝」、只能重启 App 的问题：服务 API 端口在每次重启后变化，现在每次请求前重新读取端口，连接失败时自动重读并重试一次
- 修复内核进程残留：sing-box 子进程纳入 Job Object 统一托管，服务意外终止时内核进程一并结束，不再作为孤儿进程残留在后台占用 TUN 虚拟网卡与代理端口；服务启动时还会自动清理历史残留的孤儿内核进程；停止失败时如实保持运行状态并上报错误，先优雅停止、超时后强制结束并确认
- 关闭代理失败不再抛出未处理异常：失败原因与启动 / 重启一致，经状态流在界面展示
- helper 请求超时由 5 秒放宽至 15 秒：服务端启停含就绪探测与优雅停止确认（最长约 10 秒），原先客户端超时先触发、误报操作失败
- 操作失败提示更准确：优先展示服务返回的内核退出原因（含 sing-box 输出），而非原始网络异常文本

#### 🧩 应用

- 修复内核命令（启动 / 停止等）失败后错误提示未正确显示或无法恢复的问题：失败信息此前未参与状态相等性判断，界面感知不到状态变化
- 修复删除追加规则时确认对话框操作无效的问题（状态框架迁移回归）

### ♻️ 优化

- 状态管理框架由 Riverpod 全面迁移至 flutter_bloc + get_it：内核事件统一收口至 VpnBloc，各页面状态改由对应 Cubit 提供（内部重构，对外行为不变）

### 📦 内核与依赖

- 内核封装 [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box) 升级至 **v3.0.3**：包含上述 Windows 稳定性修复（v3.0.2）并随附重编的 `clash_sing_helper.exe`（amd64 / arm64）；v3.0.3 仅新增插件侧 CI 订阅转换回归门禁，无运行时变化


## [2.0.5] - 2026-10-17

本次为小版本更新，聚焦**内核跟进与依赖升级**：随 flutter_sing_box 3.0.1 修复 Clash h2 传输层路径解析，sing-box 内核升级至 v1.14.3，并升级多项应用依赖。

### 🐛 问题修复

- 修复 Clash h2 传输层 `h2-opts.path` 的解析：现按标量字符串解析并直接透传（原先当作列表、仅取第一个非空项）。mihomo 规范中 h2 的 `Path` 本就是纯字符串、不接受数组形式——与 `http-opts` 的轮换多路径列表不同，h2 只取单一路径

### 📦 内核与依赖

- 内核封装 [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box) 升级至 **v3.0.1**：修复上述 Clash h2 转换问题，并将 sing-box 内核升级至 **v1.14.3**（Android 与 Windows amd64 / arm64 双架构二进制同步更新）
- 升级 go_router（18.1.0）、tray_manager（0.8.0）、material_ui（1.7.0）、cupertino_ui（1.1.3）等依赖版本


## [2.0.4] - 2026-10-07

本次为小版本更新，聚焦**内核封装 v3.0.0 适配与 Clash 订阅转换增强**：随 flutter_sing_box 3.0.0 完成配置模型层的适配切换，Clash 订阅新增 snell / socks5 / http 代理转换支持与传输层参数级增强。

### ✨ 新功能

#### 🔄 Clash 订阅转换增强

- Clash 代理转换新增支持：**snell**（v4 协议；v5 节点按与 mihomo 一致的兼容策略自动降级为 v4 连接）、**socks5**（用户名 / 密码透传）、**http**（纯 HTTP 代理，`tls: true` 时按 HTTPS 代理映射 SNI / 证书校验 / ALPN）
- `socks5` 且 `tls: true` 的节点跳过：sing-box 的 socks 出站不支持 TLS，此类节点无法连通，跳过以免产出必然失败的出站
- 传输层参数级转换增强：ws 的 `max-early-data` / `early-data-header-name` / path 内嵌 `?ed=` 参数、`v2ray-http-upgrade`（httpupgrade 形态）、gRPC service name、http 的 method / path / headers、h2 的 host / path

### ♻️ 优化

- 自定义 User-Agent 逻辑统一至设置存储（`SettingsStorage.userAgent`），移除独立的 `UserAgentUtil` 工具类（行为不变，内部收敛单一来源）
- 应用切换到 flutter_sing_box 3.0.0 生成的 sealed 配置模型（内部重构，对外行为不变）

### 📦 内核与依赖

- 内核封装 [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box) 升级至 **v3.0.0**：配置模型层按 sing-box 官方 JSON Schema 重新生成（sealed 类层级判别、未知类型 / 未建模段落透传保真），并包含上述 Clash 转换增强


## [2.0.3] - 2026-10-06

本次版本聚焦**订阅协议支持扩展**：分享链接（Base64）与 Clash 订阅的解析转换覆盖更多协议与参数，订阅 DNS 配置得到正确转换，并在导入时新增配置校验；同时 sing-box 内核升级至 v1.14.2，Windows 托盘稳定性与资源管理得到优化。

### ✨ 新功能

#### 🔗 分享链接（Base64 订阅）支持更多协议

- 新增 `ss://`、`vless://`、`vmess://` 分享链接解析（与已有的 hysteria / hysteria2 / anytls / trojan 汇合）
- `ss://` 链接支持 SIP003 `plugin` 插件参数
- 链接参数支持：`sni` / `peer`、`servername` 与逗号分隔 `alpn`；hysteria / hysteria2 的 `mport` 多端口语法映射为 sing-box `server_ports`

#### 🔄 Clash 订阅转换覆盖更多协议

- Clash 代理转换为 sing-box 出站新增支持：vmess、vless（含 Reality 与 `flow`）、Shadowsocks（含插件选项）、hysteria2 与 Realm（`realm` / `realm_opts` 端口映射）
- 传输层处理扩展至 `ws` / `grpc` / `httpupgrade` / `http` 及裸 TCP

#### 🌐 Clash DNS 配置转换

- Clash `dns.nameserver-policy` 现已正确转换为 sing-box DNS 服务器及对应的解析规则链，命中策略域名的出站自动分配 `domain_resolver`
- 订阅携带的 DNS 规则改为**优先插入**生成规则列表（原先追加在末尾），确保优先于模板默认规则生效

#### ✅ 订阅导入配置校验

- 导入订阅时对生成的 sing-box 配置进行 JSON Schema 校验（三种源格式统一收敛于此检查点）
- 校验仅作诊断：失败时记录带路径标注的错误详情，**不阻断导入**——避免 schema 严格校验误伤内核本身容忍的新版本或服务商自定义字段

### ♻️ 优化

- Windows 托盘服务迁移至 tray_manager 0.7+ 原生 API：托盘图标直接从应用资源加载，退出时显式反注册并释放原生资源，避免残留；托盘初始化失败时降级处理，不再阻塞应用启动
- 桌面端默认窗口尺寸调整为 856×700（原 856×640）
- 清理不再使用的依赖（material_ui、path、path_provider 等）

### 📦 内核与依赖

- 内核封装 [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box) 升级至 **v2.1.1**：sing-box 内核升级至 **v1.14.2**（Windows amd64 / arm64 双架构二进制同步更新），并包含上述分享链接解析、Clash 转换与 DNS 转换增强（详见上文各节）
- 升级相关依赖版本


## [2.0.2] - 2026-09-22

本次版本新增 **Android TV 支持（Beta 预览版）**——手机与 Android TV 共用同一 APK，运行时自动识别设备形态切换 TV 界面；同时修复 **32 位 Android（armeabi-v7a）** 安装包在 32 位设备上的启动闪退问题，旧款 32 位设备与电视盒子可正常安装使用；并新增 **Windows ARM64 设备支持**——单一 `x64` 安装包通吃 amd64 与 arm64 设备，ARM64 设备上内核原生运行。

### ✨ 新功能

#### 📺 Android TV 支持（Beta 预览版）

- 手机与 Android TV 共用同一 APK，无需单独下载；启动时自动识别设备形态，TV 设备进入专属 TV 界面
- TV 主界面采用侧边导航栏（NavigationRail）布局，全部交互支持遥控器 D-pad 操作
- TV 首页：代理开关大卡片与当前订阅摘要
- TV 代理页：左侧代理分组列表 + 右侧节点网格，焦点驱动快速选择节点
- TV 订阅页与局域网 Web 导入：导入期间在 TV 上开启临时网页，手机扫码（二维码）或浏览器访问推送订阅链接；一次性提交，超时自动关停
- TV 日志页：日志自动滚动到底部，支持按日志级别过滤
- TV 精简设置页：主题、语言、允许不安全连接、日志级别与版本信息
- 首次启动导入的订阅自动设为当前订阅

#### 📲 32 位 Android 支持

- 修复旧版 `armeabi-v7a`（32 位）安装包在 32 位设备上启动即闪退的问题：mmkv 2.x 仅提供 64 位原生库，32 位设备加载失败导致崩溃；32 位构建车道现自动降级使用 mmkv 1.3.17，原生依赖随 `pubspec.lock` 自动配对同版本 AAR
- `universal` 安装包调整为仅包含 64 位架构（arm64/x86_64），32 位设备请下载 `armeabi-v7a` 版本

#### 💻 Windows ARM64 支持

- Windows 二进制改为 **amd64 / arm64 双架构**打包：单一 `x64` 安装包同时支持两种架构设备，无需单独下载
- ARM64 设备（如骁龙笔记本）上：应用 UI 由 Windows 内置 x64 模拟层运行，sing-box 内核与系统服务以**原生 arm64** 运行，兼顾兼容与性能
- amd64 设备行为不变；老用户覆盖安装即自动完成内核升级（同名文件校验替换）

### ♻️ 优化

- 通知权限申请改为 best-effort：权限被拒绝或申请失败不再阻断主流程

### 📦 内核与依赖

- 内核封装 [flutter_sing_box](https://github.com/clash-sing/flutter_sing_box) 升级至 **v2.1.0**：Windows 端二进制改为 amd64/arm64 双架构打包（见上文「Windows ARM64 支持」）；并包含 v2.0.5 的 mmkv 版本约束放宽（支持降级至 1.3.x，32 位 Android）与 Android 原生 mmkv 依赖随 `pubspec.lock` 自动配对同版本 AAR
- 升级相关依赖版本并调整 SDK 约束

### 🔗 完整变更日志

[v2.0.1...v2.0.2](https://github.com/clash-sing/clash_sing_app/compare/v2.0.1...v2.0.2)

## [2.0.1] - 2026-09-15

本次为小版本更新，聚焦**订阅管理体验修复与优化**：本地文件导入全面改用规范 file URI，并优化桌面端窗口尺寸与布局显示。

### 🐛 问题修复

- 修复导入本地文件订阅时，路径包含 `#`、空格或中文等特殊字符导致解析失败的问题：本地文件链接统一归一化为规范 file URI
- 修复订阅卡片在部分场景下的布局适应问题

### ♻️ 优化

- 调整桌面端主窗口默认尺寸（1024×768 → 856×640），优化桌面端显示
- 桌面端订阅表单隐藏扫码按钮，仅移动端显示

### 📦 内核与依赖

- sing-box 内核升级至 v1.14.1
- sing-box 内核封装：[flutter_sing_box](https://github.com/clash-sing/flutter_sing_box) 升级至 **v2.0.4**
- 升级 `file_picker` 至 13.0.0、`mobile_scanner` 至 7.4.2

### 🔗 完整变更日志

[v2.0.0...v2.0.1](https://github.com/clash-sing/clash_sing_app/compare/v2.0.0...v2.0.1)

## [2.0.0] - 2026-09-14

本次为大版本更新，正式推出 **Windows 桌面版**；Android 与 Windows 端同时支持 **sing-box、Clash、V2Ray** 订阅，并新增应用内检查更新功能，移动端代理页面交互全面优化。

### ✨ 新功能

#### 🖥️ Windows 桌面版（全新发布）

- 提供安装包，安装、升级一键完成
- 系统托盘常驻：关闭窗口默认最小化到托盘，后台保持代理运行，可随时从托盘唤起或退出
- 支持系统代理模式切换与端口设置
- 支持开机自启
- 桌面端采用侧边栏导航布局
- 重复启动应用时自动激活已打开的窗口

#### 📥 订阅格式

- Android 与 Windows 端同时支持 **sing-box、Clash、V2Ray** 三种订阅格式

#### 🔄 应用内检查更新

- 设置页新增「检查更新」入口，并支持开启自动检查更新
- 弱网下检查更新不再无限等待，失败时显示具体原因

#### 📱 移动端优化

- 代理页面重构为标签页布局
- 节点列表支持排序，并记住排序偏好
- 选中节点时显示其所属的分组链路
- 优化订阅表单字段顺序，并标注选填项

### 🐛 问题修复

- 修复 Clash API 端口设置不生效的问题
- 修复系统代理模式切换时偶发的异常
- 修复重复启动应用时可能误唤醒其他程序的问题
- 修复安装 / 卸载时因程序未完全退出导致失败的问题
- 修复设置弹窗误触遮罩关闭的问题
- 修复日志页面偶发报错与筛选菜单状态不同步的问题
- 改善 Windows 端 emoji 表情显示

### 📦 内核

- sing-box 内核升级至 v1.14.0
- sing-box 内核封装：[flutter_sing_box](https://github.com/clash-sing/flutter_sing_box) 升级至 **v2.0.1**

### 🔗 完整变更日志

[v1.2.11...v2.0.0](https://github.com/clash-sing/clash_sing_app/compare/v1.2.11...v2.0.0)

## [1.2.11] - 2026-06-27

本次更新聚焦于**订阅管理体验优化**，并补全首页遗漏的国际化文案，同时将内核切换为正式发布版本。

### ✨ 新功能

- **高亮显示当前选中的订阅项**：读取全局状态中的当前 `profileId`，与订阅卡片比对，为选中项设置高亮背景色（`surfaceContainerHighest`），让用户在订阅列表中一眼定位当前使用的配置。

### 🐛 问题修复

- 提取移动端首页的硬编码中文文本为国际化字符串，新增 `noSubscriptions` 和 `importSubscriptionTip` 多语言键值，覆盖简体中文、繁体中文、英文。

### 📦 内核与依赖

- `flutter_sing_box` 内核升级至 **v1.1.4**。
- 升级 `device_info_plus`、`package_info_plus` 等依赖版本。

### 🔗 完整变更日志

[v1.2.10...v1.2.11](https://github.com/clash-sing/clash_sing_app/compare/v1.2.10...v1.2.11)

## [1.2.10] - 2026-06-23

本次更新聚焦于**多语言（国际化）体系的完善与重构**，覆盖简体中文、英文、繁体中文三种语言，让更多用户获得原生语言体验。

### ✨ 新功能

#### 🌐 多语言支持完善

- 首页连接状态卡片、代理节点、订阅信息等多处界面完成国际化
- 新增节点选择、连接状态等场景的多语言文案
- 完善繁体中文（zh-Hant）翻译，覆盖全部界面

### 🐛 问题修复

- 修复英文翻译错误，补全设置页 / 代理页 / 订阅页等页面的多语言文案

### ♻️ 优化与重构

- **国际化架构重构**：使用 Flutter 生成的本地化类（`AppLocalizations.supportedLocales`）替代硬编码语言列表，移除 `app_constants` 中的语言配置
- 移除手动语言解析回调，新增 `locale_extensions.dart` 工具，优化语言选项展示
- 将应用标题字段 `appName` 重命名为 `appTitle`，规范命名
- 清理未使用的国际化字符串，优化订阅删除提示文案

### 🔗 完整变更日志

[v1.2.9...v1.2.10](https://github.com/clash-sing/clash_sing_app/compare/v1.2.9...v1.2.10)

## [1.2.9] - 2026-06-22

自上一个发布版本 **v1.0.9** 以来，本次更新累计迭代 15 个小版本（1.1.0 → 1.2.9），包含 150+ 次提交。本次大版本对**移动端界面进行了全面重构**，新增完整的代理节点管理、订阅管理、日志系统，并升级了 sing-box 内核与多项依赖。

### ✨ 新功能

#### 🏠 首页 / 连接页面（全新重构）

- 重构移动端首页连接界面，新增配置文件状态卡片与空配置占位视图
- 新增 **IP 信息展示**，集成 IP 查询 API 自动获取当前出口 IP
- 新增代理连接状态管理，首页实时显示 VPN 运行状态
- 新增代理组快速切换、节点选择交互

#### 🌐 代理节点页面（Proxies，全新页面）

- 全新移动端代理页面，支持**可展开/收起的代理分组**卡片
- 支持**全部展开 / 全部收起**代理分组
- 支持点击节点**切换选中节点**，并加入选择保护逻辑
- 支持代理分组**延迟测速**
- 支持**滚动定位**到指定代理分组
- 支持**列表 / 网格视图切换**展示节点
- 合并规则模式 / 全局模式切换逻辑

#### 📋 订阅管理（Subscription）

- 新增订阅**选择、删除**操作，删除时带二次确认弹窗
- 订阅卡片支持**点击网页 URL 跳转**、编辑入口
- 新增加载中 / 错误状态的同步展示

#### 📜 日志系统

- 新增**自定义日志级别**设置，并持久化存储
- 重构日志视图模型，支持**流订阅暂停 / 恢复**与日志过滤
- 优化日志级别解析逻辑，移除重复的级别前缀

#### ⚙️ 全局设置

- 新增**自定义 User-Agent** 功能（设置页弹窗修改）
- 新增**测试 URL 配置**功能，并同步至 sing-box 配置

### 🐛 问题修复

- 修复选择订阅时未持久化配置 ID 的问题
- 修复更新订阅时未传递配置名称的问题
- 修复首页代理延迟显示缺少 `ms` 单位的问题
- 修复移动端日志页面 `dispose` 时未清理 Provider 状态导致的状态残留
- 修复移动端日志级别解析与重复前缀问题
- 修复代理视图模式映射关系错误，并优化网格项点击效果
- 修复滚动定位到代理分组时的逻辑问题（折叠已展开分组以更精确滚动）
- 修复代理组展开状态与 Provider 不同步的问题

### ♻️ 优化与重构

- **存储层抽象**：抽象键值存储接口（`KeyValueStorage`），解耦原生依赖，支持单元测试；改用 `flutter_sing_box` 提供的 `ProfileStorage` / `CsSettingsStorage`
- 统一移动端代理列表与网格的子项组件，提取代理节点列表项为独立组件，改用 `ListView.builder` 提升性能
- 统一各页面 ViewModel 的 Profile 重载逻辑（StateWrapperVm）
- 移除已废弃的 `OutboundsPage`、SingBox 覆写页面及相关路由
- 简化首页 / 代理页面冗余代码与注释，统一卡片样式与交互细节

### 📦 内核与依赖升级

- **sing-box 内核封装**：`flutter_sing_box` 升级至 **v1.1.3**
- 适配 **file_picker 12.x** API 变更
- 升级 Flutter / Dart SDK、Riverpod、及多项依赖
- 使用 Flutter 配置变量替换硬编码的 SDK 版本

### 🤖 Android 适配

- 自定义 Android 启动画面背景颜色与图标
- 更新 Android 启动图标
- 配置 **ABI 分离构建**，优化安装包体积
- 集成 JNI 插件以扩展 Android 平台能力

### 🔗 完整变更日志

[v1.0.9...v1.2.9](https://github.com/clash-sing/clash_sing_app/compare/v1.0.9...v1.2.9)
