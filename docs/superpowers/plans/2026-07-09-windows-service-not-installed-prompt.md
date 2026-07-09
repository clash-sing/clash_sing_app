# Windows 服务未安装提示对话框 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让 `clash_sing_app` 在 Windows 首页检测到 `clash_sing_service` 未安装时，弹出纯提示对话框（本次运行只弹一次），用于验证检测链路。

**Architecture:** 复用上一轮已实现的 `windowsServiceStatusProvider`（`FutureProvider<WindowsServiceStatus>`）。在 `_HomePageMobileState.build` 内用 `ref.listen` 订阅它（替代原 `ref.watch`，避免未使用变量）——FutureProvider 由 `loading→data` 的状态变化触发一次回调，当 `data == notInstalled` 时弹 `AlertDialog`。用文件级 top-level `bool` 保证本次运行只弹一次。文案走三套 ARB + `flutter gen-l10n`。

**Tech Stack:** Dart / Flutter、Riverpod 3.0（`WidgetRef.listen` + `AsyncValue.whenData`）、`flutter_sing_box`（`WindowsServiceStatus` 枚举）、Flutter i18n（ARB → `lib/generated/` 的 `S` 类）。

> **关于测试（重要决策）**：本轮不写单元测试。理由：(1) 弹窗逻辑是 `ref.listen` + `showDialog` 的 UI 副作用，依赖 `BuildContext` / Riverpod 订阅生命周期，单测成本高、收益低；(2) i18n 文案是 `flutter gen-l10n` 的 codegen 产物，正确性由工具 + 编译期（`S.of(context).xxx` 的 getter 存在性）保证；(3) 与上一轮 spec 一致——"provider 行为依赖平台与 helper，按 spec 走手动验证"。故每个 Task 的"测试"环节 = 静态分析（`flutter analyze`）+ 手动验证清单。

## Global Constraints

- **语言**：代码注释与 git commit 消息一律用**简体中文**。
- **单仓库**：本轮仅改 `clash_sing_app`。默认分支 `main`，**当前工作分支 `dev`**——所有 git 命令在 `d:\projs_dg\clash_sing_app` 目录、`dev` 分支上执行。
- **GitNexus 合规（强制）**：修改任何现有 symbol 前，用 GitNexus MCP 跑 `impact({target, direction:"upstream"})` 并确认 blast radius；提交前跑 `detect_changes({scope:"compare", base_ref:"main"})`。HIGH/CRITICAL 须先告知。
- **生成文件不可手改**：`lib/generated/` 由 `flutter gen-l10n` 生成，本计划的 ARB 改动后必须跑 gen-l10n。
- **i18n**：模板 `lib/l10n/app_zh.arb`，输出类 `S`，支持 en / zh / zh-Hant 三套。ARB 是纯 JSON（无 `@key` metadata），新 key 用 camelCase。
- **依赖**：不引入新依赖。`flutter_riverpod`（提供 `AsyncValue`）、`flutter_sing_box`（提供 `WindowsServiceStatus`）均已 import。
- **SDK**：Dart `^3.11.0`，Flutter `>=3.41.0`。

## File Structure

| 文件 | 动作 | 职责 |
|------|------|------|
| `lib/l10n/app_zh.arb` | Modify | 新增 `serviceNotInstalledTitle` / `serviceNotInstalledMessage`（模板） |
| `lib/l10n/app_en.arb` | Modify | 同上（英文） |
| `lib/l10n/app_zh_Hant.arb` | Modify | 同上（繁体中文） |
| `lib/generated/app_localizations*.dart` | 生成 | `flutter gen-l10n` 自动生成（不手改） |
| `lib/src/ui/home/mobile/home_page_mobile.dart` | Modify | top-level `_windowsServicePromptShown` flag；`build` 内 `ref.listen` 监听未安装并弹窗；新增 `_showNotInstalledDialog` 方法 |

> 挂载点确认（来自 spec §4）：[responsive_layout.dart](../../../lib/src/ui/widgets/responsive_layout.dart) 对 `desktopUI == null` fallback 到 `mobileUI`，而 [home_page.dart](../../../lib/src/ui/home/home_page.dart) 传入 `desktopUI: null`——故 Windows 任意窗口宽度都渲染 `HomePageMobile`，改 `home_page_mobile.dart` 是唯一正确位置。

---

## Task 1：i18n 新增"服务未安装"文案

**Files:**
- Modify: `lib/l10n/app_zh.arb`
- Modify: `lib/l10n/app_en.arb`
- Modify: `lib/l10n/app_zh_Hant.arb`
- 生成: `lib/generated/`（由 `flutter gen-l10n` 产生）

**Interfaces:**
- Produces: `S.of(context).serviceNotInstalledTitle`（`String`）、`S.of(context).serviceNotInstalledMessage`（`String`）。复用已有 `S.of(context).ok`。

- [ ] **Step 1: 在 `app_zh.arb`（模板）追加 2 个 key**

用 Edit 工具，把文件最后一个 key 行替换为"该行加逗号 + 两个新 key"。

`old_string`（精确匹配现有最后一行 key）：
```
  "importSubscriptionTip": "点击导入订阅以开始使用"
```

`new_string`：
```
  "importSubscriptionTip": "点击导入订阅以开始使用",
  "serviceNotInstalledTitle": "未检测到系统服务",
  "serviceNotInstalledMessage": "代理功能依赖的 clash_sing_service 尚未安装。"
```

- [ ] **Step 2: 在 `app_en.arb` 追加 2 个 key**

`old_string`：
```
  "importSubscriptionTip": "Tap to import subscription to get started."
```

`new_string`：
```
  "importSubscriptionTip": "Tap to import subscription to get started.",
  "serviceNotInstalledTitle": "System service not detected",
  "serviceNotInstalledMessage": "The clash_sing_service that proxy depends on is not installed."
```

- [ ] **Step 3: 在 `app_zh_Hant.arb` 追加 2 个 key**

`old_string`：
```
  "importSubscriptionTip": "點擊匯入訂閱以開始使用"
```

`new_string`：
```
  "importSubscriptionTip": "點擊匯入訂閱以開始使用",
  "serviceNotInstalledTitle": "未偵測到系統服務",
  "serviceNotInstalledMessage": "代理功能依賴的 clash_sing_service 尚未安裝。"
```

- [ ] **Step 4: 生成 i18n 代码**

在 `clash_sing_app` 目录运行：
```
flutter gen-l10n
```
Expected: 命令成功退出，无错误。`lib/generated/app_localizations.dart` 等文件被更新。

- [ ] **Step 5: 验证生成的 getter 存在**

运行（grep 生成的 Dart 文件确认两个新 getter 已生成）：
```
flutter analyze lib/generated
```
Expected: No issues found。若报错说明 ARB JSON 格式有误（逗号/引号），回到 Step 1-3 检查。

- [ ] **Step 6: Commit**

在 `clash_sing_app` 目录（`dev` 分支）：
```bash
git add lib/l10n/app_zh.arb lib/l10n/app_en.arb lib/l10n/app_zh_Hant.arb lib/generated
git commit -m "feat(i18n): 新增 Windows 服务未安装提示文案"
```

---

## Task 2：首页监听未安装状态并弹出提示对话框

**Files:**
- Modify: `lib/src/ui/home/mobile/home_page_mobile.dart`

**Interfaces:**
- Consumes: `windowsServiceStatusProvider`（`FutureProvider<WindowsServiceStatus>`，[windows_service_providers.dart](../../../lib/src/common/windows_service_providers.dart)）；`WindowsServiceStatus` 枚举（经现有 `import 'package:flutter_sing_box/flutter_sing_box.dart';` 可见，**无需新增 import**）；`AsyncValue`（经现有 `import 'package:flutter_riverpod/flutter_riverpod.dart';` 可见）；`S.of(context).serviceNotInstalledTitle` / `.serviceNotInstalledMessage` / `.ok`（Task 1）。
- Produces: 无新对外接口（纯 UI 副作用，方法为 `_` 私有）。

> **与 spec §5.1 的细微调整**：spec 写"于现有 `ref.watch` 之后新增 `ref.listen`"。实现时**以 `ref.listen` 取代原 `ref.watch`**——本场景只需副作用订阅（弹窗），不需要把值读到 widget 树；`ref.listen` 本身会触发 provider 求值（与 watch 等价的订阅效果），保留未使用的 `windowsServiceStatus` 局部变量会触发 `unused_local_variable` 警告。故删除 watch、改用 listen。

- [ ] **Step 1: 合规——对将被修改的 symbol 跑 impact**

用 GitNexus MCP：
```
impact({target: "_HomePageMobileState", direction: "upstream"})
```
Expected: 直接持有者为 `HomePage` / `ResponsiveLayout`，LOW 风险。若报 HIGH/CRITICAL 或非预期流程受影响，停下告知用户再继续。

- [ ] **Step 2: 在文件顶部加 top-level flag**

用 Edit 工具，在 `class HomePageMobile` 声明前插入 flag。

`old_string`：
```
class HomePageMobile extends ConsumerStatefulWidget {
```

`new_string`：
```
/// 本次 App 运行是否已弹过"服务未安装"提示。
///
/// top-level 可变状态：与 widget 生命周期解耦，切 tab / rebuild / 热重载都不会重弹；
/// 只有冷启动 App 才重置。属验证性临时代码。
bool _windowsServicePromptShown = false;

class HomePageMobile extends ConsumerStatefulWidget {
```

- [ ] **Step 3: 用 `ref.listen` 取代 `ref.watch` 并接弹窗副作用**

用 Edit 工具，替换 build 顶部的 watch 为 listen 块。

`old_string`（精确匹配现有两行 watch）：
```
    final stateWrapper = ref.watch(stateWrapperVMProvider);
    final windowsServiceStatus = ref.watch(windowsServiceStatusProvider);
```

`new_string`：
```
    final stateWrapper = ref.watch(stateWrapperVMProvider);

    // 服务未安装时弹提示对话框（验证检测链路用）。本次运行只弹一次。
    // 用 ref.listen 订阅：既触发 provider 求值（替代原 watch），又能在状态变化时执行弹窗副作用。
    ref.listen<AsyncValue<WindowsServiceStatus>>(
      windowsServiceStatusProvider,
      (previous, next) {
        next.whenData((status) {
          if (!_windowsServicePromptShown &&
              status == WindowsServiceStatus.notInstalled) {
            _windowsServicePromptShown = true;
            if (!mounted) return;
            _showNotInstalledDialog(status);
          }
        });
      },
    );
```

- [ ] **Step 4: 新增 `_showNotInstalledDialog` 方法**

用 Edit 工具，在 `build` 方法结束与 `_buildEmptyView` 之间插入新方法。

`old_string`（build 的 return 结束 + 下一个方法签名，唯一）：
```
    );
  }

  Widget _buildEmptyView() {
    return SizedBox(
```

`new_string`：
```
    );
  }

  /// 弹出"系统服务未安装"提示对话框（验证检测链路用）。
  ///
  /// 正文末尾附带实际 [status] 枚举名，便于一眼确认检测链路返回值（验证用）。
  void _showNotInstalledDialog(WindowsServiceStatus status) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(S.of(context).serviceNotInstalledTitle),
        content: Text(
          '${S.of(context).serviceNotInstalledMessage}\n'
          '检测状态：${status.name}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(S.of(context).ok),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyView() {
    return SizedBox(
```

> `showDialog` 的 builder 用独立的 `dialogContext` 参数，避免遮蔽 `State.context`；`pop` 用 `dialogContext`。

- [ ] **Step 5: 静态分析确认无破坏**

在 `clash_sing_app` 目录：
```
flutter analyze lib/src/ui/home/mobile/home_page_mobile.dart
```
Expected: No issues found。常见错误：若提示 `WindowsServiceStatus` 未定义，检查 `flutter_sing_box` import 是否存在（文件第 13 行应有 `import 'package:flutter_sing_box/flutter_sing_box.dart';`）；若提示 `serviceNotInstalledTitle` 未定义，确认 Task 1 的 `flutter gen-l10n` 已执行。

- [ ] **Step 6: 合规——detect_changes 对比默认分支**

用 GitNexus MCP：
```
detect_changes({scope: "compare", base_ref: "main"})
```
Expected: 受影响范围限于 `home_page_mobile.dart`（`_HomePageMobileState`、新增私有方法与 top-level flag）；无意外波及。若报 HIGH/CRITICAL 或非预期流程，停下告知。

- [ ] **Step 7: Commit**

在 `clash_sing_app` 目录（`dev` 分支）：
```bash
git add lib/src/ui/home/mobile/home_page_mobile.dart
git commit -m "feat(windows): 首页检测到服务未安装时弹出提示对话框"
```

- [ ] **Step 8: 手动验证（Windows 实机）**

在 Windows 上：
```
flutter run -d windows
```

验证清单（spec §8）：
1. **未安装 → 弹窗**：确保服务未安装（管理员执行 `clash_sing_helper.exe uninstall`，或从未安装）→ 冷启动 App → 进首页 → **弹出对话框**，正文末尾显示 `检测状态：notInstalled`。
2. **只弹一次**：关掉弹窗 → 切到其他 tab 再回首页 → **不重复弹**（top-level flag 生效）。
3. **服务在 → 不弹**：管理员执行 `clash_sing_helper.exe install`（会自动 start）→ 冷启动 App → 进首页 → **不弹**。
4. **正文文案正确**：切换 App 语言到 en / zh-Hant，重复步骤 1，确认对话框标题与正文为对应语言。

> 注：`install` 需管理员权限且依赖合法 `helper.json` 的 `execute`/`config` 指向真实文件；本轮 `config` 指向的 `sing-box-config.json` 尚未生成（见上一轮 spec §7）。**状态检测本身**（notInstalled）不依赖该配置文件存在，步骤 1 可独立验证；步骤 3 若因 config 缺失导致 install 失败，可改用「在系统中手动安装服务」或跳过。

- [ ] **Step 9: 确认 git 工作区干净**

```
git status
```
Expected: nothing to commit, working tree clean（Task 1 + Task 2 两个 commit 已落）。
