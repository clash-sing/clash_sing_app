# AGENTS.md

This file provides guidance to AI coding agents (e.g. Claude Code) when working with code in this repository.

## Project Overview

Clash Sing App — 基于 Flutter 开发、集成 [sing-box](https://github.com/SagerNet/sing-box) 内核的跨平台代理客户端，支持 Clash 配置格式。Android 端已发布（手机与 Android TV **共/用同一 APK**，运行时探测形态切换 UI，见「Android TV 形态」）；Windows 桌面端已发布（桌面专属界面、托盘常驻、开机自启、系统服务托管）；macOS 开发中，iOS / Linux 计划中。

本仓库位于多仓库工作区（`dg.code-workspace`）中，与三个兄弟仓库协作（路径相对本仓库根）：

- `../flutter_sing_box` — 自研 sing-box 内核 Flutter 插件；App 依赖其 pub.dev 发布版，本地联调见「flutter_sing_box 本地联调」
- `../clash_sing_service` — 桌面端 helper：以系统服务方式托管 sing-box 进程，Windows 系统服务机制详见该仓库的 AGENTS.md
- `../clash-sing` — 对外公开发布仓库（无代码，仅 README/LICENSE），专职承接 release 对外发布（见「发布」）

## Build & Run

```bash
# 获取依赖
flutter pub get

# 代码生成（修改了 json_serializable 注解或 drift 表定义后必须执行）
# 注：新版 build_runner 默认删除冲突输出，旧参数 --delete-conflicting-outputs 已被移除，传入会警告并忽略
dart run build_runner build

# 开发时持续监听并重新生成（根目录 build_runner.bat 即此命令的快捷方式）
dart run build_runner watch

# 静态分析（flutter_lints 6）
flutter analyze

# 测试（test/ 目录大体镜像 lib/src 结构：blocs/ common/ data/ desktop/ storage/ theme/ tv/ ui/ utils/；helpers/ 是测试假件）
flutter test                                     # 全部
flutter test test/utils/proxies_sort_test.dart   # 单个文件
flutter test --name "关键词"                      # 按名称过滤单个测试

# 运行
flutter run                # Android
flutter run -d windows     # Windows 桌面
flutter run -d macos       # macOS 桌面

# 构建
flutter build apk --release                      # universal APK
flutter build apk --release --split-per-abi      # 分架构（arm64-v8a / armeabi-v7a / x86_64）
flutter build apk --target-platform android-arm64
flutter build apk --debug --target-platform android-x64   # TV 模拟器用；模拟器是 x86_64，装不了 arm64 包
flutter build windows --release
flutter build macos --release
./scripts/build_macos.sh                         # macOS 本地构建 + DMG 打包（支持 --arch arm64|x86_64|universal）

# 国际化文件生成（修改 lib/l10n/*.arb 后自动执行）
flutter gen-l10n
```

Android 签名需要 `android/app/release.keystore` 和 `android/local.properties` 中的签名配置。

### flutter_sing_box 本地联调

`pubspec.yaml` 依赖声明为 pub.dev 的 `flutter_sing_box` 发布版（具体版本号以 `pubspec.yaml` 当前声明为准，此处不硬编码以防发版后漂移），CI 构建走此路径。与 `../flutter_sing_box` 源码联调时，启用 `dependency_overrides` 段并重新 `flutter pub get`，此后修改插件源码 App 端立即生效、无需发布：

```yaml
dependency_overrides:
  flutter_sing_box:
    path: ../flutter_sing_box
```

> **提交前必查**：CI（release.yml）不会拉取上级目录的插件源码，override 处于启用态时构建必然失败。该段的当前状态以 `pubspec.yaml` 实际内容为准（不在此处静态断言，防与仓库实际漂移）：联调期间保持启用，**提交/发版前务必注释还原**并 `flutter pub get` 验证。

### macOS 本地测试环境（Swiftly + Xcode 27）

- 现象：本机跑 `flutter test` / `dart run` 时，Dart 的 native build hook 编译 `objective_c`（经 `path_provider_foundation` 引入）报 `KernelKit requires -fdefine_target_os_macros`。
- 原因：hook 不读 `CC`，回退到 PATH 上的 `clang`；Swiftly 默认 5.7.3 自带的 clang 13 无法编译 Xcode 27 SDK。
- 修复：`swiftly use xcode --global-default`（一次性；Xcode 版本以 `xcode-select -p` 为准）。只想影响单条命令时用 `swiftly run <cmd> +xcode`。
- 需要固定 Swift 5.7.3 的仓库（如 `sing-box-for-apple`）用仓库内 `.swift-version` 隔离，不受全局默认影响。
- 回退：`swiftly use 5.7.3 --global-default`。切换后已打开的终端可能需要 `hash -r` 或重开。

### 分支

日常开发在 `develop` 分支进行；`main` 是默认分支，仅作 PR 合并目标。

### 发布

推 tag 前在仓库根先跑 `./scripts/check_release_ready.sh` 做发版就绪检查（Git Bash / CI 均可执行；拦截 dependency_overrides 启用态、build number 未递增、迁移门槛 `kV1MigrationBuild` 被改等已知发版踩坑）。CI 侧已自动接入：`ci.yml` 在 PR 中运行 `--pr --base "$BASE_REF"`（拦截 override 与 `kV1MigrationBuild` 变更；主版本号已变时强制校验 `+N` 递增，进 `main` 的 PR 若版本未变仅发提示），`release.yml` 的 `verify-tag` 在推送 `v*` tag 后运行 `--tag "$TAG"` 做硬门禁（排除自身 tag 后与上一版本 tag 比对）。

推送 `v*` tag 触发 `.github/workflows/release.yml`，多车道并行构建后统一发布（任一构建 job 失败则整体不发布）：

- **verify-tag**（ubuntu）：前置门禁，校验 tag 指向的提交位于 `main` 分支主线（`--first-parent`），并调用 `./scripts/check_release_ready.sh --tag "$TAG"` 校验版本号一致、无 path override、`+N` 构建号递增与 `kV1MigrationBuild` 冻结；非 `main` 主线误推 `v*` tag 或未通过检查时在创建草稿 Release 前直接失败。
- **prepare-release**（ubuntu）：幂等创建 draft release（已存在则复用）。产物传递**不走 actions/upload-artifact**——仓库的 Actions 存储配额曾被其默认 90 天保留累积耗尽（2.16GB，月度用量判定下删光存量仍被拒上传），release 资产不占该配额，故各车道改名后 `gh release upload --clobber` 直传 draft。注意 prepare-release 与 release 两个 job 无 checkout，gh 命令必须显式 `--repo` 指定仓库（否则 gh 调 git 推断远端失败）。
- **build-android**（ubuntu，`environment: release`）：build_runner → 按单步 env 从 secrets 注入签名（KEYSTORE_BASE64 / KEY_ALIAS / KEY_PASSWORD / STORE_PASSWORD）→ 构建 universal + split-per-abi APK（`--target-platform android-arm64,android-x64`，均 64 位 ABI）→ `if: always()` 清理 keystore → 改名直传 draft（`ClashSing-Android-<tag>-universal/arm64-v8a/x86_64.apk`）。
- **build-android-32**（ubuntu，`environment: release`）：32 位车道——sed 把 pubspec 的 mmkv 临时降为 1.3.17 后构建 armeabi-v7a APK（`ClashSing-Android-<tag>-armeabi-v7a.apk`），同上使用单步 env 注入签名并在构建后立即清理。gradle 侧从 pubspec.lock 自动配对同版原生 AAR（android/AGENTS.md「mmkv 依赖替换规则」）；机制设计见 `docs/superpowers/specs/2026-09-22-mmkv-32bit-android-dual-lane-design.md`。
- **build-windows**（windows）：build_runner → 下载 Inno Setup 7.1.0 并校验官方 SHA256 后静默安装 → 复用 `.\scripts\build_windows.ps1` 打安装包 → 改名直传 draft（`ClashSing-Windows-<tag>-x64.exe`）。
- **build-macos**（macos，`environment: release`，`matrix: [arm64, x86_64]`）：受**仓库变量** `vars.MACOS_RELEASE_ENABLED == 'true'` 门控。未开启时自动跳过且 `release` job 显式放行 `build-macos == skipped`，不阻塞 Android / Windows 发版；开启后在 `pub get` 与 `build_runner` 之后按单步 env 注入 Apple 证书/描述文件/公证 API Key，校验两份 Developer ID 描述文件的 Team ID / Bundle ID / 有效期与非开发态，调用 `./scripts/build_macos.sh --arch <arm64|x86_64>` 完成编译、Hardened Runtime + Timestamp 重签、DMG 签名与 Apple 公证装订，`if: always()` 清理临时钥匙串与凭据，改名直传 draft（`ClashSing-macOS-<tag>-arm64.dmg`、`ClashSing-macOS-<tag>-x64.dmg`），自动被下游 `release` job 收录进 `SHA256SUMS`、`SHA256SUMS.sig` 与 SLSA 构建溯源证明；开启后任一架构失败则阻断整次 Release 转正。
- **release**（`environment: release`）：先下载 Release 上全部 `ClashSing-*` 安装包（产物名须以 `ClashSing-` 开头才会被收录），生成 `SHA256SUMS` 上传到同一 Release，用 `UPDATE_SIGNING_KEY` 签出 `SHA256SUMS.sig` 一起上传（Windows 的 App 内更新要用；没有配置、或和 `common/release_signature.dart` 里的公钥不是一对时失败，不转正），并在公开仓库上通过 `actions/attest-build-provenance` 生成 SLSA 构建溯源证明；首次转正前这一步下载或上传失败时 Release 停在 draft，重跑 release job 即可；重跑已转正的 Release 时，取到 Release 上现有的清单且内容不变就不重新上传（取不到时照常上传）。在已发布的 tag 上 Re-run all jobs 时，构建车道会替换安装包；若有车道失败、release job 被跳过，Release 上的清单会和安装包对不上，要再跑通一次 release job 更新清单。gh 无 `release generate-notes` 子命令（易误记，只有 `release create --generate-notes`），用 REST API `POST /releases/generate-notes` 取 body，末尾追加「校验」一节（Linux / macOS / Windows 三种核对 SHA256 的方法），再 `release edit --draft=false` 转正，直接在本仓库对外发布（不再同步到外仓 `clash-sing/clash-sing`）。

手动触发的构建验证已拆分为独立的 `.github/workflows/ci-verify.yml`（Actions 页面 → Verify Build (No Secrets) → Run workflow）：全程不接触生产签名 Secrets（仅 `contents: read` 权限），Android 车道现场用 `keytool` 生成一次性自签 keystore 跑通完整 release 构建，macOS 车道使用默认 Ad-hoc 签名验证 `arm64` / `x64` 双架构 DMG 构建并在 `arm64` 车道以清空受限 entitlements 的方式运行 `RunnerTests` 原生 Swift XCTest 单测；四个验证车道（verify-android / verify-android-32 / verify-windows / verify-macos）产物留 artifact **1 天**（`retention-days: 1`，勿改回默认 90 天）供检查，用于推正式 tag 前零副作用地验证 CI 链路；注意 Run workflow 按钮仅在 workflow 文件存在于默认分支 main 时出现，实际执行用的是所选分支上的 workflow 定义。

> 发行说明有两个互不相通的手工来源：根 `CHANGELOG.md` 与 `release-notes/v<版本>.{zh,en}.md`。CI 的 Release Notes 由 REST `POST /releases/generate-notes` 从提交自动生成（末尾追加「校验」一节），**不读取** `release-notes/`，别指望两者自动同步。

### Windows 打包

正式发布已由 CI（release.yml 的 build-windows job）完成，该 job 直接复用本地脚本；日常调试打包仍走脚本（版本号由脚本从 pubspec.yaml 读取并经 ISCC `/D` 注入）：

```powershell
.\scripts\build_windows.ps1    # flutter build windows --release → ISCC 编译 setup.iss
```

- 安装包脚本为根目录 `setup.iss`，产物 `build\installer\ClashSing-Setup-<版本>-x64.exe`；其中 AppId 固定不变，是升级识别同一应用的关键，勿改。
- 依赖 Inno Setup ≥ 7.0.2（官方 `ChineseSimplified.isl`）。CI 从官方 GitHub Release 静默安装并锁定 7.1.0——choco 社区包滞留 6.x 不可用。脚本内 `Find-ISCC` 在多版本并存时自动选版本最高者（windows-latest runner 预装 6.x，"命中即返回"会误选旧版导致编译失败）。
- 直接 `ISCC setup.iss` 也能编译，但版本号会兜底为 `0.0.0` 与 App 不一致——仅限调试安装包脚本本身时使用。
- `scripts/logo/gen_logo.py`：由 `scripts/logo/` 下的两份矢量源生成应用里的标志和各平台的图标（用法见文件开头）。
- `scripts/extract_flag_images.py`：从 `assets/fonts/NotoColorEmoji.ttf` 取出国旗图写进 `assets/flags/`，同时生成 `lib/src/ui/widgets/flag_image_codes.dart`（用法与依赖见文件开头和 `assets/fonts/README.md`）。
- `scripts/app_icon.ps1`：旧脚本，只写两个 Windows ico（`windows/runner/resources/app_icon.ico`、`assets/desktop/logo.ico`）和 Android TV 横幅（`tv_banner.png`），会覆盖 `gen_logo.py` 的产物；入库的图标用 `gen_logo.py` 生成。
- Android 平台目录另有 `android/AGENTS.md`，记录签名、mmkv 模块替换、ABI splits 等平台细节。

### macOS 打包与签名

本地打包与 CI 正式发布共用 `./scripts/build_macos.sh`（单一来源）：

```bash
./scripts/build_macos.sh                     # 默认当前宿主架构
./scripts/build_macos.sh --arch arm64        # Apple Silicon (build/installer/ClashSing-macOS-<版本>-arm64.dmg)
./scripts/build_macos.sh --arch x86_64       # Intel (build/installer/ClashSing-macOS-<版本>-x64.dmg)
./scripts/build_macos.sh --arch universal    # 通用双架构 (build/installer/ClashSing-macOS-<版本>-universal.dmg)
```

- **签名配置分层**：仓库内 `macos/Runner/Configs/Signing.xcconfig` 保持无账号默认态（`DEVELOPMENT_TEAM =` 空、`CODE_SIGN_IDENTITY = -`、`MACOS_CODE_SIGN_STYLE = Automatic`），个人调试在同目录建 gitignored 的 `Signing.local.xcconfig` 覆盖；CI 构建期由 `build_macos.sh` 生成临时 `BuildOverrides.local.xcconfig`（退出自动清理）覆盖为 `Manual` 并注入 Team ID、正式 Bundle ID 与描述文件 UUID。重签阶段从 Xcode 已展开的 `.xcent`（或已签二进制）提取解析后的 entitlements 并加 `--options runtime --timestamp --generate-entitlement-der`，避免把未展开的 `$(TeamIdentifierPrefix)` 字面量写入签名。
- **启用 CI 正式发布所需 GitHub 配置**：
  - **Repository Variable**（Settings → Secrets and variables → Actions → Variables，注意不可配在 Environment Variables，因为 job 级 `if:` 在加载 `environment` 前求值）：
    - `MACOS_RELEASE_ENABLED`：设为 `true` 启用 `release.yml` 中的 `build-macos` 车道。
  - **`release` Environment Secrets**（Settings → Environments → `release`；二进制文件用 `base64 -i <文件> | tr -d '\n'` 编码）：
    - `MACOS_CERT_P12_BASE64`：`Developer ID Application` 证书与私钥导出的 `.p12`（Base64）
    - `MACOS_CERT_PASSWORD`：`.p12` 导出密码
    - `MACOS_TEAM_ID`：10 位 Apple Developer Team ID
    - `MACOS_BUNDLE_ID`：主 App 正式 Bundle ID（如 `com.clashsing.app`）
    - `MACOS_TUNNEL_BUNDLE_ID`（可选）：隧道扩展正式 Bundle ID，留空默认 `<MACOS_BUNDLE_ID>.PacketTunnel`
    - `MACOS_RUNNER_PROFILE_BASE64`：主 App 的 Developer ID `.provisionprofile`（Base64）
    - `MACOS_TUNNEL_PROFILE_BASE64`：隧道扩展的 Developer ID `.provisionprofile`（Base64）
    - `MACOS_NOTARY_KEY_BASE64`：App Store Connect API `.p8` 私钥（Base64）
    - `MACOS_NOTARY_KEY_ID`：App Store Connect API Key ID
    - `MACOS_NOTARY_ISSUER_ID`（可选）：组织账号 Team API Key 填入 Issuer UUID；个人账号 Individual API Key 留空（脚本自动省略 `--issuer`）
- **Apple TN3134 前置条件**：开启 `MACOS_RELEASE_ENABLED=true` 前，需完成 `macos/PacketTunnel` 向 System Extension（`packet-tunnel-provider-systemextension`）的原生改造并生成配套的两份 Developer ID 描述文件。

## Architecture

flutter_bloc（Cubit 为主）+ get_it，feature-based 目录结构：

```
lib/
├── main.dart              # 入口（初始化链见下）
├── generated/             # i18n 生成代码（S 类）
├── l10n/                  # ARB 国际化文件（app_zh.arb 为模板，另有 en / zh_Hant）
└── src/
    ├── blocs/             # 状态中枢：每个 feature 一个 Cubit（vpn 为事件驱动 Bloc），见「状态管理」
    ├── common/            # app_router（GoRouter）、pubspec_reader（运行时读版本号）、rule_definition（规则类型注册表）、dropdown_state_service（下拉菜单状态广播）、update_checker（版本检查）、app_updater（安卓和 Windows 的 App 内更新）、release_signature（Windows：核对 SHA256SUMS 的签名，发版公钥在这里）、subscription_auto_updater（订阅自动更新调度）、background_subscription_update（安卓：界面进程不在时由系统任务更新订阅）、emoji_font_loader（Windows 彩色 emoji 字体）、cjk_font_loader（Windows 随包的中文字体 CsSansSC）、bundled_root_certs（Windows 随包的根证书）
    ├── constants/         # 常量（排序模式、日志级别、追加规则目标等）
    ├── data/              # api/（DioClient 网络层）+ models/（json_serializable 数据模型）
    ├── desktop/           # 桌面端服务与桌面专属表现：TrayService（托盘 + 菜单模型）、AutoStartService（开机自启）、ExitProxyService（退出时按代理状态与设置停代理）、WindowsInstaller（App 内更新：启动安装程序，管理员确认后退出 App）、desktop_platform / desktop_shortcuts / desktop_look（平台判定、快捷键、鼠标平台尺寸与配色）、initial_window / window_caption_bar（窗口初始化与自绘标题栏）、window_wash / frame_front（连上、断开时外框从下往上换颜色）、reduced_motion（读系统有没有关动画）、speed_history（网速曲线）、smooth_wheel（Windows 上滚轮的平滑滚动，对所有页面生效）
    ├── storage/           # 持久化：SettingsStorage（MMKV 偏好）、SettingsResolver（按订阅回退解析 UA / 测试 URL / 证书校验）、db/（drift：AppDatabase、ProfileRepository、AppendRuleRepository、LegacyMigrator / migration_runner）
    ├── theme/             # Material 3 主题（明暗模式）、桌面配色 app_tone、设计尺寸 design_scale、出厂屏幕密度 stable_density、TV 主题
    ├── tv/                # TV 形态检测 TvDetectService、局域网 Web 导入服务（见「Android TV 形态」）
    ├── ui/                # 页面，按 feature 分目录 + widgets/ 共享组件
    └── utils/             # 工具（Clash→sing-box 配置合并、节点排序、网络错误文案、本地网络权限、TUN 协议栈等）
```

**UI 层约定**：每个 feature 目录下 `<feature>_page.dart` 是跨平台壳，经 `ResponsiveLayout` 分发到三种形态实现：`mobile/`（默认分支，多数 feature 的桌面端也复用它）、`tv/`（Android TV）、桌面专属实现。桌面专属实现只存在于五处，且拼写不一致——`lib/src/ui/main/destop/`（目录名即此拼写，**不是** desktop）、`lib/src/ui/split_tunneling/desktop/`、`lib/src/ui/append_rules/desktop/`、`lib/src/ui/settings/desktop/` 与 `lib/src/ui/subs/desktop/`（正常拼写；后三个按平台分发，窗口多窄都用它；桌面的设置页没有「全局设置」这一层，那几项直接排在页里）。所有状态类（Cubit/Bloc + State）统一放 `lib/src/blocs/<feature>/`，`vm/` 目录已随 riverpod 迁移废弃。

**入口初始化链**（main.dart）：框架绑定（Windows 上是带滚轮平滑的 `DesktopBinding`）→ 全局异常捕获（`PlatformDispatcher.onError` + `FlutterError.onError` → AppLogger 记日志）→ `initDependencies()`（get_it 装配）→ MMKV 初始化（Windows 下根目录在 CoreStorage 存储根的 `mmkv/`）→ 桌面窗口（`prepareDesktopWindow`，window_manager：Windows / macOS 隐藏系统标题栏，Linux 保留；上次关掉时的位置和尺寸还在某块屏幕上就照着开，否则默认尺寸放不进屏幕时收小并居中；要读 MMKV，所以排在它后面；这一步不显示窗口，runApp 后首帧画出来才显示，开机自启带 `--autostart` 且托盘就绪时保持隐藏）→ `TrayService.init()` → `PubspecReader.init()` → `sl<FlutterSingBox>().init()` → `TvDetectService.init()` → `TvIntro.armFromDevice()`（仅 TV：读系统版本定开场里标志的大小，最多等 300 ms）→ `StableDensity.init()` → `EmojiFontLoader.load()`、`CjkFontLoader.load()` 与 `BundledRootCerts.install()`（并行；最后一个要在第一次联网之前）→ `waitForBackgroundUpdate()`（仅安卓：等后台更新订阅的进程退出，最多 10 秒；必须在打开数据库之前，两个进程不同时写）→ `AppDatabase` + `migrateIfNeeded()`（一次性 SQLite 迁移，必须在 MMKV 与 PubspecReader 之后）→ `await ProfileRepository.ready` / `AppendRuleRepository.ready` → `fillMissingUpdateInterval`（仅 TV：把早先导入、更新周期为空的订阅补成每天一次）→ `MergeSingboxConfig.merge()`（幂等补规则集 `initial_path`）→ runApp → 首帧后 `showDesktopWindow()` → `SubscriptionAutoUpdater.start()`。其中 MMKV / FlutterSingBox / TvDetect / StableDensity / EmojiFontLoader / CjkFontLoader / BundledRootCerts / 数据库迁移与两个 Repository 的首次加载都必须在 runApp **之前** await；「允许不安全连接」不再在启动时全局同步，下载时按订阅经 `SettingsResolver` 单请求覆盖。

### Android TV 形态

TV 与手机共用同一 APK，无独立 TV 包，靠启动时的形态探测切换 UI。四条链路拼起来才完整：

- **形态探测**：`src/tv/tv_detect.dart` 的 `TvDetectService` 启动时经原生 channel（`isTv`）查询一次，结果全程不变；原生侧双重判定 `uiMode == TELEVISION || hasSystemFeature(leanback)`（部分盒子 uiMode 返回 NORMAL，只判一项会漏），非 Android 平台 channel 抛 `MissingPluginException` 兜底 false。Dart 侧消费方直接读取 `TvDetectService.instance.isTv`（启动时一次性探测，无状态）。
- **形态分发**：`ui/widgets/responsive_layout.dart` 的 `ResponsiveLayout` 接收 `mobileUI` / `desktopUI` / `tvUI` 三份实现，**先判 TV 再判宽度断点**——TV 屏宽必然命中 desktop 断点，顺序反了就永远进不去 TV 分支。未传 `tvUI` 的 feature 自动回退原分支，因此 TV 改造可按 feature 渐进交付（当前已有 `tv/` 实现的 feature：home / log / main / proxies / settings / subs）。
- **焦点**：`ui/widgets/tv/` 下 `TvCard` / `TvStyle` / `TvFocusScope`（首焦管理 + 焦点意外丢失后按方向键恢复到首个可聚焦项）；根部的 `TvRoot` 换 TV 色调、按 960 宽的画布整体放大，并丢掉确认键按住时的连发。TV 无触摸屏，一切交互走 D-pad，改 TV 页面不能只验触控。
- **Web 导入**（界面上叫「用手机添加订阅」）：TV 上敲订阅链接不现实，`src/tv/web_import_service.dart` 在导入流程期间起一个局域网 HTTP 服务（随机端口、一次性提交、默认 5 分钟超时自动关停，仅导入期间存活），手机浏览器打开 `http://<TV的IP>:<端口>` 粘贴链接推送给 TV。页面在 `ui/subs/tv/web_import_page_tv.dart`。
- **Android 侧声明**（`android/app/src/main/AndroidManifest.xml`）：activity 同时挂 `LAUNCHER` 与 `LEANBACK_LAUNCHER` category，`android.software.leanback` 与 `android.hardware.touchscreen` 均为 `required="false"`——不强制 leanback 才不影响手机侧载安装，不声明 touchscreen 可选会被部分 TV 环境拒装。
- **验证与测试**：`docs/superpowers/tv-verify-checklist.md` 是 TV 改动的手动验证清单（模拟器 D-pad 全流程、返回键逐层、盒子真机复验项），改 TV 代码后照它走一遍；测试放 `test/tv/`（探测与服务）与 `test/ui/**/*_tv*_test.dart`（各页 TV 形态）。

## Key Patterns

- **内核通信**：通过 `flutter_sing_box` 插件与 sing-box 交互。内核层已由 `src/blocs/vpn/vpn_bloc.dart` 的 `VpnBloc` 统一订阅（`VpnState` 暴露 proxyState / clashMode / groups / clientStatus / error / failure），启停等命令经 Bloc 事件入口；其余状态由各 feature 的 Cubit 派生（`GroupCubit`/`SubscriptionItemCubit` 等）。原 `sing_box_providers.dart` 已删除。移动端走 VPN Service；Windows 端经 helper（工作区兄弟仓库 `../clash_sing_service`）托管的系统服务，机制详见该仓库的 AGENTS.md；macOS 端通过宿主内置 `PacketTunnel` App Extension（`macos/PacketTunnel/`，deployment target 13.0，经 SPM 引入 `https://github.com/singbox-libbox/libbox-apple.git` 的 `Libbox.xcframework`）托管 sing-box 内核，与主 App 通过 App Group 共享目录交换 `using_config.json`、`command.sock`、`Logs/box.log`（超过 2 MB 轮转为 `box.prev.log`）与 `last_tunnel_error.json`。内核代理状态 `ProxyState` 为**密封类**（flutter_sing_box 2.0.0 起：`ProxyStopped()` / `ProxyStarting()` / `ProxyStopping()` / `ProxyStarted()`），判断状态用 switch 模式匹配，不要比较枚举常量。
- **服务单例 + 测试注入**：跨平台服务（`TvDetectService` / `WebImportService` / `ExitProxyService` / `AutoStartService`）统一采用「静态 `instance` 单例 + 另开一条供测试构造隔离实例的入口」的写法：无状态依赖的用工厂命名构造（`TvDetectService.fresh()` / `WebImportService.forTest()`），有平台依赖的用构造函数注入可替换项（`ExitProxyService(isWindows:, keepProxyOnExit:, applier:)`，`AutoStartService` 同思路注入注册表读写接口）。新增此类服务时沿用该模式，单测才不必碰真实平台 API；`TrayService` 的测试入口是 `TrayService.forTest()`（当作已经初始化，没有原生图标和菜单）。
- **日志**：统一走 `AppLogger`（`src/utils/app_logger.dart`，基于 logger 包的 d/i/w/e 分级输出，可选 tag、自动附加错误堆栈）；全局未处理异常已在 main.dart 入口捕获并交给 AppLogger 记录。
- **更新检查**：逻辑在 `common/update_checker.dart`，UI 在 `ui/widgets/update_check_flow.dart`。先读下载站 `https://dl.clashsing.com/version.json`（和 `manifest.json` 一起更新，清单先换；UA 为 `ClashSing/<版本> (<平台>)`），读不到或内容不对再查 GitHub 发版页的跳转；下载页跟着来源走，下载站读到的去官网下载页（中英文各一页），GitHub 读到的去 Releases 页；macOS、Linux 点「前往下载」打开下载页。安卓（含 TV）和 Windows 点「更新」后在 App 内下载安装：`common/app_updater.dart` 读 `https://dl.clashsing.com/manifest.json`，按正在运行的架构选包（不用 universal，它的 versionCode 更小），断点续传、核对 sha256，安装包从下载站下不了时改从 GitHub 下（地址也在清单里，清单读不到就算失败）；`ui/widgets/app_update_dialog.dart` 是对话框，哪一步没有成功就引导去下载页（TV 用二维码）；原生侧在 `MainActivity.kt`（`canInstallApk` / `openInstallSettings` / `installApk`）。Windows 的安装包没有代码签名，所以下载前先取同一版的 `SHA256SUMS` 和 `SHA256SUMS.sig`，用 `common/release_signature.dart` 里的公钥核对，签名由 `release.yml` 用 `UPDATE_SIGNING_KEY` 做；安装由 `desktop/windows_installer.dart` 启动安装程序（`/SILENT /INAPPUPDATE=<App 的进程号>`），管理员确认通过后 App 正常退出，`setup.iss` 等它退出后安装，再用原来用户的身份打开 App（没有装成也打开）。安装包文件名 `ClashSing-Android-<tag>-<架构>.apk`、`ClashSing-Windows-<tag>-x64.exe` 和发版流程一致，改名要同步改这里。启动后延迟数秒静默检查（仅发现新版本才弹窗，失败只记日志不打扰），同一本地日检查成功过就跳过（`SettingsStorage.lastAutoUpdateCheckDay`）；设置页可手动触发，不受这个限制；由设置项开关控制。改 UA、请求频率或下载地址时同步改 `PRIVACY.md`。
- **退出行为（Windows / macOS）**：`desktop/exit_proxy_service.dart` 在退出时按「保持代理开启」设置决定是否停内核——关闭（默认）则走与手动关闭同一路径（Windows helper `/stop` → 系统代理写回打开前的设置；macOS `stopVPNTunnel`），开启则留给后台服务或 `PacketTunnel` 继续托管；macOS 另在 `_MyAppState.didRequestAppExit` 拦截 `⌘Q` / Dock Quit 并与 `TrayService.isQuitting` 去重；best-effort，异常只记日志不阻断退出。
- **系统代理端口回退（仅 Windows）**：Windows 端系统代理端口支持自动回退，设置页在首选与实际不同时显示实际端口。
- **断开途中退出与关机（仅 Windows）**：正在断开时退出不看「保持代理开启」设置，都等内核停完、系统代理写回再退出（`desktop/exit_proxy_service.dart`）。重启、关机、注销时由主窗口（`windows/runner/flutter_window.cpp` 处理 `WM_ENDSESSION`）关掉 App 开的系统代理。
- **Android 17 适配**：目标版本 37。Android 17 及以上写配置时给 tun 入站写 `stack=gvisor`，订阅自带的 `stack` 也换掉（`utils/tun_stack.dart`），绕开本地网络保护导致的隧道 TCP 无声超时；连接前申请 `ACCESS_LOCAL_NETWORK`（`utils/local_network_permission.dart`，手机与 TV 两条入口都接），拒绝只影响局域网访问。原生侧直接启动（开机自启 / 系统「始终开启的 VPN」）不经过 Dart 重写配置，升级后首次自启可能仍用旧配置。
- **持久化**：结构化数据用 **SQLite（drift）**：`src/storage/db/` 下 `profiles` / `append_rules` / `app_state` 三表，`ProfileRepository` / `AppendRuleRepository` 是唯一读写入口（选中态事务、配置文件原子写）；键值偏好仍用 **MMKV**（`SettingsStorage`），不使用 SharedPreferences；订阅配置文件本体存 `<存储根>/profiles/profile_<id>.json`（存储根与路径契约由插件 `CoreStorage` 持有；merge 末尾写 `using_config` / `selected_profile_name` 交接键供原生侧定位配置，写 `default_group` 供安卓通知栏「下一个节点」在这个组里换）。旧版本的 profile JSON 与附加规则由 `LegacyMigrator` 在启动时一次性迁入（门槛常量 `kV1MigrationBuild`，发布后冻结；迁移失败不写门槛、下次启动重试，本次不阻断启动）。按订阅个性化（UA / 测试 URL / 证书校验）经 `SettingsResolver` 解析：订阅值优先，空值回退全局。
- **状态管理**：**已统一为 `flutter_bloc` + `get_it`**：状态类放 `lib/src/blocs/<feature>/`（`XxxCubit` + `XxxState`，手写 Equatable/copyWith），依赖经 `sl<T>()` 注入（`src/injection.dart`），根级 `MultiBlocProvider` 在 `main.dart` 挂载；UI 用 `context.watch/select/read` 与 `BlocBuilder` 消费；`VpnState.clientStatus` 每秒都变，只有它变时不通知 `context.watch/select`（`VpnBlocProvider`），要用它的地方用 `BlocBuilder` / `BlocSelector` / `BlocListener`。新增状态先建 Cubit，不要再引入其它状态管理库。迁移设计见 `docs/superpowers/specs/2026-10-25-riverpod-to-bloc-migration-design.md`。
- **路由**：GoRouter，底部导航使用 `StatefulShellRoute.indexedStack` 保持各 tab 状态。独立页面（subscription 编辑、全局设置等）作为顶层路由。
- **数据模型**：`data/models/` 用普通 Dart 类 + `json_serializable`（当前无 freezed 模型）；订阅、附加规则与选中态使用 drift 生成的数据类（`storage/db/app_database.g.dart`），改表后需要重新 `build_runner`。
- **国际化**：模板文件为 `lib/l10n/app_zh.arb`，输出类名为 `S`（`lib/generated/`），支持 en/zh/zh-Hant，`nullable-getter: false`（`S.of(context)` 返回非空）。

## Code Generation

项目大量使用代码生成，以下文件由工具自动生成，**不要手动编辑**：

- `*.g.dart` — json_serializable 与 drift 生成文件（如 `src/storage/db/app_database.g.dart`）
- `lib/generated/` — 国际化生成文件

修改 `@JsonSerializable` 注解、drift 表定义或 ARB 文件后，运行对应的生成命令。

## 其他约定

- **非构建输入**：`docs/superpowers/`（specs / plans 留档，含 TV 验证清单）入库但仅作参考；`.superpowers/sdd/`（SDD 过程产物）已被 gitignore。二者都不是代码或构建输入，勿当代码重构。
- **资源目录**：`assets/icons/`、`assets/images/`、`assets/desktop/`、`assets/fonts/`、`assets/flags/`、`assets/certs/`；`assets/fonts/` 同时承载 Windows 彩色 emoji 字体与中文字体 CsSansSC（该目录资产声明仅给 windows，运行时注册，见 `common/emoji_font_loader.dart`、`common/cjk_font_loader.dart`）与新界面的字体子集（RobotoFlex / CsSymbols / CsDisplayCjk 等，经 pubspec `fonts:` 全平台打包，许可证随包）。`assets/flags/` 是从 emoji 字体取出的国旗图，Windows 和 macOS 上节点国旗画它（见 `ui/widgets/flag_badge.dart`），资产声明只给这两个平台。`assets/certs/mozilla-roots.crt` 是 Mozilla 信任的根证书，也只给 windows：Dart 在 Windows 上只认系统里已有的根证书，新装的系统缺很多；内容会过时，发版前看一次有没有新的（出处写在文件开头）。`assets/desktop/tray/` 是 Windows 托盘的单色猫图标（按尺寸手工导出，不由 `gen_logo.py` 生成；没连的那组不透明度是 70%），资产声明也只给 windows。
- **平台子文档**：`android/AGENTS.md` 记录 Gradle / 签名 / mmkv 模块替换 / ABI splits / Manifest 等 Android 平台细节。
