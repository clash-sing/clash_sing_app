# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Clash Sing App — 基于 Flutter 开发、集成 [sing-box](https://github.com/SagerNet/sing-box) 内核的跨平台代理客户端，支持 Clash 配置格式。当前 Android 平台已完成，其他平台（Windows/macOS/iOS/Linux）开发中。

## Build & Run

```bash
# 获取依赖
flutter pub get

# 代码生成（修改了 freezed/riverpod_annotation 注解后必须执行）
# 注：新版 build_runner 默认删除冲突输出，旧参数 --delete-conflicting-outputs 已被移除，传入会警告并忽略
dart run build_runner build

# 运行（Android）
flutter run

# 构建 APK（release）
flutter build apk --release

# 构建 APK（指定 ABI）
flutter build apk --target-platform android-arm64

# 国际化文件生成（修改 lib/l10n/*.arb 后自动执行）
flutter gen-l10n
```

Android 签名需要 `android/app/release.keystore` 和 `local.properties` 中的签名配置。

## Architecture

MVVM + Riverpod 3.0，feature-based 目录结构：

```
lib/
├── main.dart              # 入口：初始化 MMKV → FlutterSingBox → ProviderScope
├── generated/             # 生成代码（i18n 的 S 类、freezed/json_serializable）
├── l10n/                  # ARB 国际化文件（zh 为模板）
└── src/
    ├── common/            # 全局单例和 providers
    │   ├── app_router.dart        # GoRouter 路由定义（StatefulShellRoute 底部导航）
    │   ├── sing_box_providers.dart # sing-box 内核 Stream providers
    │   ├── dropdown_state_service.dart
    │   └── rule_definition.dart
    ├── constants/         # App 常量
    ├── data/              # 数据层：AppSettings（MMKV）、模型、存储
    ├── theme/             # Material 3 主题定义
    ├── ui/                # 页面（按功能分目录）+ 共享 widgets
    ├── vm/                # ViewModels（Riverpod Notifier，.g.dart 由 build_runner 生成）
    └── utils/             # 工具函数
```

## Key Patterns

- **内核通信**：通过 `flutter_sing_box` 插件与 sing-box 交互。`sing_box_providers.dart` 暴露 Stream providers（proxyState、clashMode、group、log），整个 App 通过 `ref.watch` 消费。
- **持久化**：全部使用 MMKV（`AppSettings` 单例），不使用 SharedPreferences。
- **状态管理**：Riverpod 3.0 + `riverpod_generator` 代码生成。ViewModel 放在 `src/vm/`，使用 `@riverpod` 注解。
- **路由**：GoRouter，底部导航使用 `StatefulShellRoute.indexedStack` 保持各 tab 状态。独立页面（subscription 编辑、全局设置等）作为顶层路由。
- **数据模型**：`freezed` + `json_serializable`，修改模型后需要重新 `build_runner`。
- **国际化**：模板文件为 `lib/l10n/app_zh.arb`，输出类名为 `S`，支持 en/zh/zh-Hant。

## Code Generation

项目大量使用代码生成，以下文件由工具自动生成，**不要手动编辑**：

- `*.g.dart` — Riverpod provider / json_serializable 生成文件
- `*.freezed.dart` — freezed 数据类生成文件
- `lib/generated/` — 国际化生成文件

修改注解或 ARB 文件后，运行对应的生成命令。

<!-- gitnexus:start -->
# GitNexus — Code Intelligence

This project is indexed by GitNexus as **clash_sing_app** (2436 symbols, 4037 relationships, 72 execution flows). Use the GitNexus MCP tools to understand code, assess impact, and navigate safely.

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
