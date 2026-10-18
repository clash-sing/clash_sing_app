# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Clash Sing App — 基于 Flutter 开发、集成 [sing-box](https://github.com/SagerNet/sing-box) 内核的跨平台代理客户端，支持 Clash 配置格式。Android 端已发布（手机与 Android TV **共用同一 APK**，运行时探测形态切换 UI，见「Android TV 形态」）；Windows 桌面端开发中（托盘、开机自启、系统服务接入已就绪，`flutter run -d windows` 可运行）；macOS/iOS/Linux 计划中。

## Build & Run

```bash
# 获取依赖
flutter pub get

# 代码生成（修改了 freezed/riverpod_annotation 注解后必须执行）
# 注：新版 build_runner 默认删除冲突输出，旧参数 --delete-conflicting-outputs 已被移除，传入会警告并忽略
dart run build_runner build

# 开发时持续监听并重新生成（根目录 build_runner.bat 即此命令的快捷方式）
dart run build_runner watch

# 静态分析（flutter_lints 6）
flutter analyze

# 测试（test/ 目录镜像 lib/src 结构：common/ desktop/ storage/ tv/ ui/ utils/）
flutter test                                     # 全部
flutter test test/utils/proxies_sort_test.dart   # 单个文件
flutter test --name "关键词"                      # 按名称过滤单个测试

# 运行
flutter run                # Android
flutter run -d windows     # Windows 桌面

# 构建
flutter build apk --release                      # universal APK
flutter build apk --release --split-per-abi      # 分架构（arm64-v8a / armeabi-v7a / x86_64）
flutter build apk --target-platform android-arm64
flutter build apk --debug --target-platform android-x64   # TV 模拟器用；模拟器是 x86_64，装不了 arm64 包
flutter build windows --release

# 国际化文件生成（修改 lib/l10n/*.arb 后自动执行）
flutter gen-l10n
```

Android 签名需要 `android/app/release.keystore` 和 `android/local.properties` 中的签名配置。

### flutter_sing_box 本地联调

`pubspec.yaml` 依赖声明为 pub.dev 的 `flutter_sing_box: ^2.1.1`，CI 构建走此路径。与 `../flutter_sing_box` 源码联调时，启用 `dependency_overrides` 段并重新 `flutter pub get`，此后修改插件源码 App 端立即生效、无需发布：

```yaml
dependency_overrides:
  flutter_sing_box:
    path: ../flutter_sing_box
```

> **提交前必查**：CI（release.yml）不会拉取上级目录的插件源码，override 处于启用态时构建必然失败。当前 `pubspec.yaml` 中该段为**启用态**（联调 3.0.0 本地源码）。发版门禁顺序（缺一不可）：插件发布 3.0.0 到 pub.dev → App pubspec 依赖升 `^3.0.0` → 注释还原 `dependency_overrides` → `flutter pub get` → analyze/test 全绿。注意：只注释还原 override 而不把依赖升到 `^3.0.0` 会直接编译失败——App 代码已使用 gen 模型 API，pub.dev 旧版没有。

### 分支

日常开发在 `develop` 分支进行；`main` 是默认分支，仅作 PR 合并目标。GitNexus 回归对比 `base_ref: "main"` 即针对 main，而非 develop。

### 发布

推送 `v*` tag 触发 `.github/workflows/release.yml`，多车道并行构建后统一发布（任一构建 job 失败则整体不发布）：

- **prepare-release**（ubuntu，仅 tag 触发）：幂等创建 draft release（已存在则复用）。产物传递**不走 actions/upload-artifact**——私有仓库的 Actions 存储配额曾被其默认 90 天保留累积耗尽（2.16GB，月度用量判定下删光存量仍被拒上传），release 资产不占该配额，故各车道改名后 `gh release upload --clobber` 直传 draft。注意 prepare-release 与 release 两个 job 无 checkout，gh 命令必须显式 `--repo` 指定仓库（否则 gh 调 git 推断远端失败）。
- **build-android**（ubuntu）：build_runner → 从 secrets 注入签名（KEYSTORE_BASE64 / KEY_ALIAS / KEY_PASSWORD / STORE_PASSWORD）→ 构建 universal + split-per-abi APK（`--target-platform android-arm64,android-x64`，均 64 位 ABI）→ 改名直传 draft（`ClashSing-Android-<tag>-universal/arm64-v8a/x86_64.apk`）。
- **build-android-32**（ubuntu）：32 位车道——sed 把 pubspec 的 mmkv 临时降为 1.3.17 后构建 armeabi-v7a APK（`ClashSing-Android-<tag>-armeabi-v7a.apk`）。gradle 侧从 pubspec.lock 自动配对同版原生 AAR（android/CLAUDE.md「mmkv 依赖替换规则」）；机制设计见 `docs/superpowers/specs/2026-09-22-mmkv-32bit-android-dual-lane-design.md`。
- **build-windows**（windows）：build_runner → 静默安装 Inno Setup 7.1.0 → 复用 `.\scripts\build_windows.ps1` 打安装包 → 改名直传 draft（`ClashSing-Windows-<tag>-x64.exe`）。
- **release**：gh 无 `release generate-notes` 子命令（易误记，只有 `release create --generate-notes`），用 REST API `POST /releases/generate-notes` 取 body 再 `release edit --draft=false` 转正；随后同步到外仓 `clash-sing/clash-sing` 对外发布（下载本仓产物 → 外仓创建 release）。本仓库是组织私有 repo，不能直接对外发布 release，公开的 `clash-sing` 仓库（无代码，仅 README/LICENSE）专职承接对外发布。

另支持 workflow_dispatch 手动触发（Actions 页面 → Run workflow）：只跑三个构建 job（build-android / build-android-32 / build-windows，prepare-release 与 release 被条件跳过；构建 job 的 if 已处理 needs 为 skipped 的场景不连带跳过），产物留 artifact **1 天**（`retention-days: 1`，勿改回默认 90 天）供检查，用于推正式 tag 前零副作用地验证 CI 链路；注意 Run workflow 按钮仅在 workflow 文件（含 `workflow_dispatch`）存在于默认分支 main 时出现，实际执行用的是所选分支上的 workflow 定义。

> 发行说明有两个互不相通的手工来源：根 `CHANGELOG.md` 与 `release-notes/v<版本>.{zh,en}.md`。CI 的 Release Notes 由 `generateReleaseNotes: true` 从提交自动生成，**不读取** `release-notes/`，别指望两者自动同步。

### Windows 打包

正式发布已由 CI（release.yml 的 build-windows job）完成，该 job 直接复用本地脚本；日常调试打包仍走脚本（版本号由脚本从 pubspec.yaml 读取并经 ISCC `/D` 注入）：

```powershell
.\scripts\build_windows.ps1    # flutter build windows --release → ISCC 编译 setup.iss
```

- 安装包脚本为根目录 `setup.iss`，产物 `build\installer\ClashSing-Setup-<版本>-x64.exe`；其中 AppId 固定不变，是升级识别同一应用的关键，勿改。
- 依赖 Inno Setup ≥ 7.0.2（官方 `ChineseSimplified.isl`）。CI 从官方 GitHub Release 静默安装并锁定 7.1.0——choco 社区包滞留 6.x 不可用。脚本内 `Find-ISCC` 在多版本并存时自动选版本最高者（windows-latest runner 预装 6.x，"命中即返回"会误选旧版导致编译失败）。
- 直接 `ISCC setup.iss` 也能编译，但版本号会兜底为 `0.0.0` 与 App 不一致——仅限调试安装包脚本本身时使用。
- `scripts/app_icon.ps1`：从 logo 资源生成各平台图标。
- Android 平台目录另有 `android/CLAUDE.md`，记录签名、mmkv 模块替换、ABI splits 等平台细节。

## Architecture

MVVM + Riverpod 3.0，feature-based 目录结构：

```
lib/
├── main.dart              # 入口（初始化链见下）
├── generated/             # i18n 生成代码（S 类）
├── l10n/                  # ARB 国际化文件（app_zh.arb 为模板，另有 en / zh_Hant）
└── src/
    ├── common/            # app_router（GoRouter）、sing_box_providers（内核 Stream providers）、pubspec_reader（运行时读版本号）、rule_definition（规则类型注册表）、dropdown_state_service（下拉菜单状态广播）、update_checker（版本检查）、emoji_font_loader（Windows 彩色 emoji 字体）
    ├── constants/         # 常量（排序模式、日志级别、追加规则目标等）
    ├── data/              # api/（DioClient 网络层）+ models/（freezed 数据模型）
    ├── desktop/           # 桌面端服务：TrayService（托盘）、AutoStartService（开机自启）、ExitProxyService（退出时按设置停代理）
    ├── storage/           # MMKV 存储封装：SettingsStorage、AppendRuleStorage（key 集中在各自 _Keys 类）
    ├── theme/             # Material 3 主题（明暗模式）
    ├── tv/                # TV 形态检测 TvDetectService、局域网 Web 导入服务（见「Android TV 形态」）
    ├── ui/                # 页面，按 feature 分目录 + widgets/ 共享组件
    ├── vm/                # 全局 ViewModel（主题/语言/代理组/内核状态包装/windows_service）
    └── utils/             # 工具（Clash→sing-box 配置合并、节点排序等）
```

**UI 层约定**：每个 feature 目录下 `<feature>_page.dart` 是跨平台壳，经 `ResponsiveLayout` 分发到三种形态实现：`mobile/`（默认分支，多数 feature 的桌面端也复用它）、`tv/`（Android TV）、桌面专属实现。桌面专属实现只存在于两处，且拼写不一致——`lib/src/ui/main/destop/`（目录名即此拼写，**不是** desktop）与 `lib/src/ui/split_tunneling/desktop/`（正常拼写）。feature 自己的 ViewModel 就近放 `ui/<feature>/vm/`，跨 feature 的全局 VM 才进 `src/vm/`。

**入口初始化链**（main.dart）：全局异常捕获（`PlatformDispatcher.onError` + `FlutterError.onError` → AppLogger 记日志）→ 桌面窗口（window_manager，关闭时按设置最小化到托盘或退出）→ TrayService → MMKV 初始化（Windows 下根目录在 ProfileStorage 的 mmkv 子目录）→ PubspecReader → `FlutterSingBox().init()` → `TvDetectService.init()` → `EmojiFontLoader.load()` → 同步「允许不安全连接」到 DioClient → runApp。其中 MMKV / TvDetect / EmojiFontLoader 三项都必须在 runApp **之前** await 完成（形态探测值与字体注册全程只初始化一次，晚于首帧就来不及）。

### Android TV 形态

TV 与手机共用同一 APK，无独立 TV 包，靠启动时的形态探测切换 UI。四条链路拼起来才完整：

- **形态探测**：`src/tv/tv_detect.dart` 的 `TvDetectService` 启动时经原生 channel（`isTv`）查询一次，结果全程不变；原生侧双重判定 `uiMode == TELEVISION || hasSystemFeature(leanback)`（部分盒子 uiMode 返回 NORMAL，只判一项会漏），非 Android 平台 channel 抛 `MissingPluginException` 兜底 false。Dart 侧消费方是 riverpod 的 `isTvProvider`。
- **形态分发**：`ui/widgets/responsive_layout.dart` 的 `ResponsiveLayout` 接收 `mobileUI` / `desktopUI` / `tvUI` 三份实现，**先判 TV 再判宽度断点**——TV 屏宽必然命中 desktop 断点，顺序反了就永远进不去 TV 分支。未传 `tvUI` 的 feature 自动回退原分支，因此 TV 改造可按 feature 渐进交付（当前已有 `tv/` 实现的 feature：home / log / main / proxies / settings / subs）。
- **焦点**：`ui/widgets/tv/` 下 `TvCard` / `TvStyle` / `TvFocusScope`（首焦管理 + 焦点意外丢失后按方向键恢复到首个可聚焦项）。TV 无触摸屏，一切交互走 D-pad，改 TV 页面不能只验触控。
- **Web 导入**：TV 上敲订阅链接不现实，`src/tv/web_import_service.dart` 在导入流程期间起一个局域网 HTTP 服务（随机端口、一次性提交、默认 5 分钟超时自动关停，仅导入期间存活），手机浏览器打开 `http://<TV的IP>:<端口>` 粘贴链接推送给 TV。页面在 `ui/subs/tv/web_import_page_tv.dart`。
- **Android 侧声明**（`android/app/src/main/AndroidManifest.xml`）：activity 同时挂 `LAUNCHER` 与 `LEANBACK_LAUNCHER` category，`android.software.leanback` 与 `android.hardware.touchscreen` 均为 `required="false"`——不强制 leanback 才不影响手机侧载安装，不声明 touchscreen 可选会被部分 TV 环境拒装。
- **验证与测试**：`docs/superpowers/tv-verify-checklist.md` 是 TV 改动的手动验证清单（模拟器 D-pad 全流程、返回键逐层、盒子真机复验项），改 TV 代码后照它走一遍；测试放 `test/tv/`（探测与服务）与 `test/ui/**/*_tv_test.dart`（各页 TV 形态）。

## Key Patterns

- **内核通信**：通过 `flutter_sing_box` 插件与 sing-box 交互。**迁移进行中**：内核层已由 `src/blocs/vpn/vpn_bloc.dart` 的 `VpnBloc` 统一订阅（`VpnState` 暴露 proxyState / clashMode / groups / clientStatus / error），启停等命令经 Bloc 事件入口；`sing_box_providers.dart` 的 Stream providers 仍供未迁移页面使用，后续按迁移设计逐步移除。移动端走 VPN Service；Windows 端经 helper 托管的系统服务（机制详见 workspace 级 CLAUDE.md）。内核代理状态 `ProxyState` 为**密封类**（flutter_sing_box 2.0.0 起：`ProxyStopped()` / `ProxyStarting()` / `ProxyStopping()` / `ProxyStarted()`），判断状态用 switch 模式匹配，不要比较枚举常量。
- **服务单例 + 测试注入**：跨平台服务（`TvDetectService` / `WebImportService` / `ExitProxyService` / `AutoStartService` / `TrayService`）统一采用「静态 `instance` 单例 + 另开一条供测试构造隔离实例的入口」的写法：无状态依赖的用工厂命名构造（`TvDetectService.fresh()` / `WebImportService.forTest()`），有平台依赖的用构造函数注入可替换项（`ExitProxyService(isWindows:, keepProxyOnExit:, applier:)`，`AutoStartService` 同思路注入注册表读写接口）。新增此类服务时沿用该模式，单测才不必碰真实平台 API。
- **日志**：统一走 `AppLogger`（`src/utils/app_logger.dart`，基于 logger 包的 d/i/w/e 分级输出，可选 tag、自动附加错误堆栈）；全局未处理异常已在 main.dart 入口捕获并交给 AppLogger 记录。
- **更新检查**：逻辑在 `common/update_checker.dart`，UI 在 `ui/widgets/update_check_flow.dart`。启动后延迟数秒静默检查（仅发现新版本才弹窗，失败只记日志不打扰），设置页可手动触发；由设置项开关控制。
- **退出行为（仅 Windows）**：`desktop/exit_proxy_service.dart` 在退出时按「保持代理开启」设置决定是否停内核——关闭（默认）则走与手动关闭同一路径（helper `/stop` → 清系统代理），开启则留给系统服务继续托管；best-effort，异常只记日志不阻断退出。
- **持久化**：全部使用 MMKV，不使用 SharedPreferences。封装在 `src/storage/`（`SettingsStorage` / `AppendRuleStorage`）。
- **状态管理**：**迁移进行中**——内核层已使用 `flutter_bloc` + `get_it`（`src/blocs/`、`src/injection.dart`）；其余状态仍为 Riverpod 3.0 + `riverpod_generator`（`@riverpod` 注解、`.g.dart` 生成）。迁移顺序与对齐约定见 `docs/superpowers/specs/2026-10-18-riverpod-to-bloc-migration-design.md`。
- **路由**：GoRouter，底部导航使用 `StatefulShellRoute.indexedStack` 保持各 tab 状态。独立页面（subscription 编辑、全局设置等）作为顶层路由。
- **数据模型**：`freezed` + `json_serializable`，修改模型后需要重新 `build_runner`。
- **国际化**：模板文件为 `lib/l10n/app_zh.arb`，输出类名为 `S`（`lib/generated/`），支持 en/zh/zh-Hant，`nullable-getter: false`（`S.of(context)` 返回非空）。

## Code Generation

项目大量使用代码生成，以下文件由工具自动生成，**不要手动编辑**：

- `*.g.dart` — Riverpod provider / json_serializable 生成文件
- `*.freezed.dart` — freezed 数据类生成文件
- `lib/generated/` — 国际化生成文件

修改注解或 ARB 文件后，运行对应的生成命令。

## 其他约定

- **非构建输入**：`docs/superpowers/`（specs / plans 留档，含 TV 验证清单）入库但仅作参考；`.superpowers/sdd/`（SDD 过程产物）已被 gitignore。二者都不是代码或构建输入，勿当代码重构。
- **资源目录**：`assets/icons/`、`assets/images/`、`assets/desktop/`、`assets/fonts/`；其中 `assets/fonts/` 在 pubspec 中仅声明给 windows 平台，承载彩色 emoji 字体（见 `common/emoji_font_loader.dart`）。
- **平台子文档**：`android/CLAUDE.md` 记录 Gradle / 签名 / mmkv 模块替换 / ABI splits / Manifest 等 Android 平台细节。

<!-- gitnexus:start -->
# GitNexus — Code Intelligence

This project is indexed by GitNexus as **clash_sing_app** (2968 symbols, 5115 relationships, 101 execution flows). Use the GitNexus MCP tools to understand code, assess impact, and navigate safely.

> Index stale? Run `node .gitnexus/run.cjs analyze` from the project root — it auto-selects an available runner. No `.gitnexus/run.cjs` yet? `npx gitnexus analyze` (npm 11 crash → `npm i -g gitnexus`; #1939).

## Always Do

- **MUST run impact analysis before editing any symbol.** Before modifying a function, class, or method, run `impact({target: "symbolName", direction: "upstream"})` and report the blast radius (direct callers, affected processes, risk level) to the user.
- **MUST run `detect_changes()` before committing** to verify your changes only affect expected symbols and execution flows. For regression review, compare against the default branch: `detect_changes({scope: "compare", base_ref: "main"})`.
- **MUST warn the user** if impact analysis returns HIGH or CRITICAL risk before proceeding with edits.
- When exploring unfamiliar code, use `query({search_query: "concept"})` to find execution flows instead of grepping. It returns process-grouped results ranked by relevance.
- When you need full context on a specific symbol — callers, callees, which execution flows it participates in — use `context({name: "symbolName"})`.
- For security review, `explain({target: "fileOrSymbol"})` lists taint findings (source→sink flows; needs `analyze --pdg`).

## Never Do

- NEVER edit a function, class, or method without first running `impact` on it.
- NEVER ignore HIGH or CRITICAL risk warnings from impact analysis.
- NEVER rename symbols with find-and-replace — use `rename` which understands the call graph.
- NEVER commit changes without running `detect_changes()` to check affected scope.

## Resources

| Resource | Use for |
|----------|---------|
| `gitnexus://repo/clash_sing_app/context` | Codebase overview, check index freshness |
| `gitnexus://repo/clash_sing_app/clusters` | All functional areas |
| `gitnexus://repo/clash_sing_app/processes` | All execution flows |
| `gitnexus://repo/clash_sing_app/process/{name}` | Step-by-step execution trace |

## CLI

| Task | Read this skill file |
|------|---------------------|
| Understand architecture / "How does X work?" | `.claude/skills/gitnexus/gitnexus-exploring/SKILL.md` |
| Blast radius / "What breaks if I change X?" | `.claude/skills/gitnexus/gitnexus-impact-analysis/SKILL.md` |
| Trace bugs / "Why is X failing?" | `.claude/skills/gitnexus/gitnexus-debugging/SKILL.md` |
| Rename / extract / split / refactor | `.claude/skills/gitnexus/gitnexus-refactoring/SKILL.md` |
| Tools, resources, schema reference | `.claude/skills/gitnexus/gitnexus-guide/SKILL.md` |
| Index, status, clean, wiki CLI commands | `.claude/skills/gitnexus/gitnexus-cli/SKILL.md` |

<!-- gitnexus:end -->
