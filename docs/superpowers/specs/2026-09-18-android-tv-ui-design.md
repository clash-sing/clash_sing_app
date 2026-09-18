# Android TV UI 适配设计

- 日期：2026-09-18
- 状态：设计评审通过，待实施
- 范围：`clash_sing_app` Android 端新增 TV 形态 UI 与交互（单 APK 内分发）

## 背景与目标

Android 端（手机形态）已发布。目标是在**同一个 APK** 内新增 Android TV 适配：D-pad 焦点导航、10-foot UI 尺度，使 TV 用户可完成代理开关、节点选择、订阅管理（经局域网 Web 导入）与日志查看。

## 决策记录

| 决策点 | 结论 | 理由 |
|---|---|---|
| 发布形态 | 单 APK 覆盖手机与 TV | 分发渠道为 GitHub sideload（代理类无法上架 Play），独立包名的商店分列收益不存在；CI/签名/Release 产物成本翻倍（现有 4 个 APK 会变 8 个）；UI 已分层，将来拆包随时可做 |
| 功能范围 | 核心+管理 | 入口仅 home / proxies / subs（列表管理）/ settings（精简版）/ log；append_rules、global_settings、split_tunneling、subscription 编辑不进 TV 入口（遥控器重输入交互价值低） |
| 订阅导入 | 局域网 Web 导入 | TV 无摄像头（扫码不可行）、遥控器输 URL 不可用；手机浏览器粘贴推送是唯一顺滑路径 |
| 架构方案 | A：壳层分支 | 延续现有「跨平台壳 + 平台子目录」模式，`tv/` 与 `mobile/` 平级；手机端零改动；按 feature 渐进交付 |
| TV 导航形态 | 左侧导航 rail | Android TV 标准范式，横屏下 rail ↔ 内容区的左右焦点切换最自然 |

## 1. TV 检测层

- `MainActivity` 现有 MethodChannel（`com.cs.clash_sing_app_channel`）新增 `isTv` 方法，双重检测：
  - `uiModeManager.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION`
  - 或 `packageManager.hasSystemFeature("android.software.leanback")`（部分非标准盒子 uiMode 返回 NORMAL，用 feature 兜底）
- Dart 侧启动时调用一次，结果存入全局 Riverpod provider（`isTvProvider`）；设备形态运行中固定，不做热切换（manifest `configChanges` 已含 `uiMode`）
- 不新增任何 pub 依赖

## 2. UI 分发层

- `ResponsiveLayout` 增加 `tvUI` 可选参数；判定顺序**先 `isTv`、再宽度断点**（TV 屏宽 1920+ 必然命中 desktop 断点，必须先判 TV）
- 未传 `tvUI` 的 feature 自动 fallback 到现有 mobile/desktop 分支——渐进交付的基础，改一个 feature 上线一个
- `MainPageTv`（`lib/src/ui/main/tv/main_page_tv.dart`）：
  - 左侧导航 rail：home / proxies / subs / settings 四个入口
  - 复用同一个 `StatefulNavigationShell` 与全部 branch（rail item 映射 branch index，机制与手机底部导航一致；`appendRules` branch 存在但 TV rail 不显示入口）
  - `log` 保持顶层路由不变，从 settings 页进入

## 3. TV 焦点与交互基础设施

新增 `lib/src/ui/widgets/tv/` 基础组件目录：

- **焦点视觉规范**：焦点项放大 ~1.05x + 高亮描边（TV 惯例的 focus scale + outline）；10-foot 尺度全面放大（hit target ≥ 64dp）
- **`TvCard` / `TvListItem` / `TvSettingTile`**：可聚焦容器封装，统一焦点视觉与 activate 行为
- **方向键遍历**：节点网格/列表用方向性焦点遍历分组（`DirectionalFocusTraversalGroup`），保证 D-pad 移动符合空间直觉
- **首焦管理**：页面进入自动聚焦第一个可交互项；焦点完全丢失时按方向键自动恢复到首焦
- **按键映射**：方向键走 Flutter 默认焦点系统；OK = activate（默认）；返回键 = 系统返回（GoRouter 弹栈天然兼容）；menu 键暂不使用

## 4. 各 feature TV 页面

页面全部放各 feature 的 `tv/` 子目录，与 `mobile/` 平级；VM 层全量复用，不新建业务状态。

| 页面 | TV 形态 |
|---|---|
| `home/tv/home_page_tv.dart` | 居中大开关卡片 + 运行状态 + 当前节点摘要 |
| `proxies/tv/proxies_page_tv.dart` | 左侧组列表 → 右侧节点大卡片网格，D-pad 空间移动 |
| `subs/tv/subs_page_tv.dart` | 订阅卡片列表 + 「Web 导入」入口卡片；更新/删除/切换当前用 D-pad 菜单对话框 |
| `settings/tv/settings_page_tv.dart` | 精简列表：Clash 模式、端口显示、日志入口、语言、主题；**不含** append_rules / global_settings / split_tunneling 入口 |
| `log/tv/log_page_tv.dart` | 全屏滚动日志 + 自动滚底开关 |

## 5. 局域网 Web 导入服务

- `WebImportService`（`lib/src/tv/web_import_service.dart`，与平台服务目录 `src/desktop/` 平级对称）：`dart:io` `HttpServer.bind('0.0.0.0', 0)` 随机端口，仅在导入流程期间存活
- 流程：
  1. TV 订阅页点「Web 导入」→ 启动服务 → 全屏显示 `http://<局域网IP>:<端口>` 大字号
  2. 手机浏览器打开极简 HTML 表单，粘贴订阅 URL + 名称 → POST
  3. TV 收到后复用现有订阅添加/校验逻辑（subs VM），成功后页面显示结果并自动关停服务
- 约束：随机端口；5 分钟无活动超时自动关停；页面退出即关停；不落盘
- 局域网 IP 取自 `NetworkInterface.list()`（type IPv4、非 loopback）
- 二维码显示为**可选增强**（需引入 qr_flutter 依赖），首轮不做

## 6. Manifest 与原生层

`android/app/src/main/AndroidManifest.xml`：

```xml
<uses-feature android:name="android.software.leanback" android:required="false"/>
<uses-feature android:name="android.hardware.touchscreen" android:required="false"/>
```

主 Activity 的 intent-filter 增加（与现有 `LAUNCHER` 同 filter，手机 launcher 不受影响）：

```xml
<category android:name="android.intent.category.LEANBACK_LAUNCHER"/>
```

`application` 增加 TV 桌面横幅：`android:banner="@drawable/tv_banner"`（320×180，从 logo 资源生成，扩展 `scripts/app_icon.ps1`）。

> 时机约束：`uses-feature` 两条随基础设施先行合入（否则部分 TV 拒绝安装）；`LEANBACK_LAUNCHER` 与 banner 随 TV 主框架合入（避免 TV 桌面过早出现不可用的入口）。

## 7. 错误处理与测试

**错误处理**
- Web 导入：端口 bind 失败自动换端口重试（最多 3 次）；手机端提交非法 URL 返回 400，TV 端 SnackBar 提示；超时/退出即关停
- 焦点丢失：方向键触发首焦恢复（见第 3 节）
- VPN 授权对话框由 TV 系统渲染，D-pad 可确认，无需 App 处理

**测试**
- 单元：`WebImportService` 用回环地址（127.0.0.1）测试 HTTP 处理、超时、非法输入
- Widget：TV 基础组件焦点遍历行为；各 TV 页面渲染冒烟测试
- 回归：`ResponsiveLayout` 新增参数不影响现有 mobile/desktop 分支（手机端零改动验证）
- 真机：Android TV emulator 方向键全流程验证 + TV 真机验证（VPN 行为、各厂商 launcher 兼容）由人工完成

## 交付顺序（每步独立可发版）

1. **基础设施**：`isTv` 检测（channel + provider）+ `ResponsiveLayout.tvUI` 参数 + Manifest 两条 `uses-feature`
2. **TV 主框架 + home**：`MainPageTv`（rail）+ `home/tv/` + `LEANBACK_LAUNCHER` + banner —— 此步后 TV 桌面正式出现入口且可开关代理
3. **proxies**：组/节点两栏 + 焦点网格
4. **subs + Web 导入**：订阅卡片列表 + `WebImportService` 全流程
5. **settings 精简版 + log**
6. **打磨**：焦点细节、列表性能、多厂商 launcher 验证

## 风险与开放问题

- `material_ui` 包对 NavigationRail 等组件的覆盖度需在实现第 2 步时确认，不足则自绘等价组件
- `flutter_sing_box` 的 VPN Service 在 TV 真机的表现需真机验证（模拟器 VPN 能力受限）
- 非标准盒子检测已用 leanback feature 兜底；若仍有个别设备误判，后续可加设置项手动切换（YAGNI，首轮不做）
