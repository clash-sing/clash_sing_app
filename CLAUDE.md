# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Clash Sing App — 基于 Flutter 开发、集成 [sing-box](https://github.com/SagerNet/sing-box) 内核的跨平台代理客户端，支持 Clash 配置格式。Android 端已发布；Windows 桌面端开发中（托盘、开机自启、系统服务接入已就绪，`flutter run -d windows` 可运行）；macOS/iOS/Linux 计划中。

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

# 测试（test/ 目录镜像 lib/src 结构：desktop/ storage/ ui/ utils/）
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
flutter build windows --release

# 国际化文件生成（修改 lib/l10n/*.arb 后自动执行）
flutter gen-l10n
```

Android 签名需要 `android/app/release.keystore` 和 `android/local.properties` 中的签名配置。

### flutter_sing_box 本地联调

`pubspec.yaml` 依赖声明为 pub.dev 的 `flutter_sing_box: ^2.0.0`（v2.0.0 已发布，CI 构建走此路径）。与 `../flutter_sing_box` 源码联调时，启用 `dependency_overrides` 段并重新 `flutter pub get`，此后修改插件源码 App 端立即生效、无需发布：

```yaml
dependency_overrides:
  flutter_sing_box:
    path: ../flutter_sing_box
```

> **注意当前状态**：develop 分支上该 override 处于**启用且已提交**的状态——App 代码已适配 flutter_sing_box 2.0.0 的 ProxyState 密封类 API，pubspec 版本声明也已同步为 `^2.0.0`。CI（release.yml）不会拉取上级目录的插件源码，override 启用时构建必然失败；合并到 main 或推 release tag 前，必须注释还原 override 并重新 `flutter pub get`。

### 分支

日常开发在 `develop` 分支进行；`main` 是默认分支，仅作 PR 合并目标。GitNexus 回归对比 `base_ref: "main"` 即针对 main，而非 develop。

### 发布

推送 `v*` tag 触发 `.github/workflows/release.yml`，两端并行构建后统一发布（任一端构建失败则整体不发布）：

- **build-android**（ubuntu）：build_runner → 从 secrets 注入签名（KEYSTORE_BASE64 / KEY_ALIAS / KEY_PASSWORD / STORE_PASSWORD）→ 构建 universal + split-per-abi APK。
- **build-windows**（windows）：build_runner → 静默安装 Inno Setup 7.1.0 → 复用 `.\scripts\build_windows.ps1` 打安装包。
- **release**：汇总两端产物（`ClashSing-Android-<tag>-<abi>.apk` / `ClashSing-Windows-<tag>-x64.exe`）创建 GitHub Release，并同步到外仓 `clash-sing/clash-sing` 对外发布。本仓库是组织私有 repo，不能直接对外发布 release，公开的 `clash-sing` 仓库（无代码，仅 README/LICENSE）专职承接对外发布。

另支持 workflow_dispatch 手动触发（Actions 页面 → Run workflow）：只跑两个构建 job、release job 被条件跳过，用于推正式 tag 前零副作用地验证 CI 链路；注意 Run workflow 按钮仅在 workflow 文件（含 `workflow_dispatch`）存在于默认分支 main 时出现，实际执行用的是所选分支上的 workflow 定义。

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
    ├── common/            # app_router（GoRouter）、sing_box_providers（内核 Stream providers）、pubspec_reader（运行时读版本号）、rule_definition（规则类型注册表）、dropdown_state_service（下拉菜单状态广播）
    ├── constants/         # 常量（排序模式、日志级别、追加规则目标等）
    ├── data/              # api/（DioClient 网络层）+ models/（freezed 数据模型）
    ├── desktop/           # 桌面端服务：TrayService（托盘）、AutoStartService（开机自启）
    ├── storage/           # MMKV 存储封装：SettingsStorage、AppendRuleStorage（key 集中在各自 _Keys 类）
    ├── theme/             # Material 3 主题（明暗模式）
    ├── ui/                # 页面，按 feature 分目录 + widgets/ 共享组件
    ├── vm/                # 全局 ViewModel（主题/语言/代理组/内核状态包装/windows_service）
    └── utils/             # 工具（Clash→sing-box 配置合并、节点排序等）
```

**UI 层约定**：每个 feature 目录下 `<feature>_page.dart` 是跨平台壳，平台实现放 `mobile/` 子目录（桌面端实现在 `lib/src/ui/main/destop/`——目录名即此拼写，不是 desktop）；feature 自己的 ViewModel 就近放 `ui/<feature>/vm/`，跨 feature 的全局 VM 才进 `src/vm/`。

**入口初始化链**（main.dart）：全局异常捕获（`PlatformDispatcher.onError` + `FlutterError.onError` → AppLogger 记日志）→ 桌面窗口（window_manager，关闭时按设置最小化到托盘或退出）→ TrayService → MMKV 初始化（Windows 下根目录在 ProfileStorage 的 mmkv 子目录）→ PubspecReader → `FlutterSingBox().init()` → 同步「允许不安全连接」到 DioClient → runApp。

## Key Patterns

- **内核通信**：通过 `flutter_sing_box` 插件与 sing-box 交互。`sing_box_providers.dart` 暴露 Stream providers（proxyState、clashMode、group、log），整个 App 通过 `ref.watch` 消费。移动端走 VPN Service；Windows 端经 helper 托管的系统服务（机制详见 workspace 级 CLAUDE.md）。内核代理状态 `ProxyState` 为**密封类**（flutter_sing_box 2.0.0 起：`ProxyStopped()` / `ProxyStarting()` / `ProxyStopping()` / `ProxyStarted()`），判断状态用 switch 模式匹配，不要比较枚举常量。
- **日志**：统一走 `AppLogger`（`src/utils/app_logger.dart`，基于 logger 包的 d/i/w/e 分级输出，可选 tag、自动附加错误堆栈）；全局未处理异常已在 main.dart 入口捕获并交给 AppLogger 记录。
- **持久化**：全部使用 MMKV，不使用 SharedPreferences。封装在 `src/storage/`（`SettingsStorage` / `AppendRuleStorage`）。
- **状态管理**：Riverpod 3.0 + `riverpod_generator` 代码生成，`@riverpod` 注解，`.g.dart` 生成。
- **路由**：GoRouter，底部导航使用 `StatefulShellRoute.indexedStack` 保持各 tab 状态。独立页面（subscription 编辑、全局设置等）作为顶层路由。
- **数据模型**：`freezed` + `json_serializable`，修改模型后需要重新 `build_runner`。
- **国际化**：模板文件为 `lib/l10n/app_zh.arb`，输出类名为 `S`（`lib/generated/`），支持 en/zh/zh-Hant，`nullable-getter: false`（`S.of(context)` 返回非空）。

## Code Generation

项目大量使用代码生成，以下文件由工具自动生成，**不要手动编辑**：

- `*.g.dart` — Riverpod provider / json_serializable 生成文件
- `*.freezed.dart` — freezed 数据类生成文件
- `lib/generated/` — 国际化生成文件

修改注解或 ARB 文件后，运行对应的生成命令。

<!-- gitnexus:start -->
# GitNexus — Code Intelligence

This project is indexed by GitNexus as **clash_sing_app** (2582 symbols, 4377 relationships, 87 execution flows). Use the GitNexus MCP tools to understand code, assess impact, and navigate safely.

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
