# Windows 服务管理迁移到 VM 实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将 Windows 系统服务（`clash_sing_service`）的状态查询与 install 操作从 `lib/src/common/windows_service_providers.dart` 迁移到新建的 `@riverpod` class Notifier `WindowsServiceVM`（位于 `lib/src/vm/`），符合项目"common 放无状态 / vm 放有状态"分界。

**Architecture:** 新建 `WindowsServiceVM`（`@Riverpod(keepAlive: true)`，保持与原手写 FutureProvider 一致的常驻语义），`build()` 返回 `Future<WindowsServiceStatus>` → 生成的 provider 暴露 `AsyncValue<WindowsServiceStatus>`，与现有消费端 `ref.listen<AsyncValue<WindowsServiceStatus>>` 签名兼容。`install()` 组装 `HelperConfig` 并调用插件层 `installService`。原 common 文件整体删除，`getWorkingDir()` 转为新文件私有 `_workingDir`。

**Tech Stack:** Flutter、Riverpod 3（`flutter_riverpod` ^3.3.1 + `riverpod_annotation` ^4.0.2 + `riverpod_generator` ^4.0.3）、`build_runner`、`flutter_sing_box`（path 依赖）。

## Global Constraints

- 代码注释与 Git commit 消息使用**简体中文**。
- 生成文件（`*.g.dart`）**不可手改**；改完注解必须跑 `dart run build_runner build --delete-conflicting-outputs`。
- **不动** `lib/src/common/sing_box_providers.dart`（其手写 provider 风格保持不变）。
- **不动**跨平台代理启停链路（`startVpn` / `stopVpn` / `serviceReload` / `StateWrapperVM`）。
- 本轮**不实现** `uninstall` / CLI 级 `start` / `stop`（插件层尚未暴露）。
- 改任何已存在 symbol 前先跑 GitNexus impact；commit 前跑 `detect_changes`（CLAUDE.md 强制）。
- 所有命令在 `d:\projs_dg\clash_sing_app` 下执行；默认分支 `main`，当前工作分支 `dev`。

---

### Task 1: 新建 `WindowsServiceVM` 并生成代码

**Files:**
- Create: `lib/src/vm/windows_service_vm.dart`
- Create (生成): `lib/src/vm/windows_service_vm.g.dart`

**Interfaces:**
- Consumes: `flutterSingBoxProvider`（来自 `src/common/sing_box_providers.dart`，`Provider<FlutterSingBox>`）；插件层 `FlutterSingBox.queryServiceStatus()` / `installService(HelperConfig)`；常量 `windowsServiceName` / `windowsServiceDisplayName` / `windowsServiceDescription`（均由 `package:flutter_sing_box/flutter_sing_box.dart` 顶层导出）。
- Produces: `windowsServiceVMProvider`（生成的 `FutureProvider<WindowsServiceStatus>`，keepAlive）—— Task 2 消费端切换到它。

- [ ] **Step 1: 写 `lib/src/vm/windows_service_vm.dart`**

完整内容：

```dart
import 'dart:io' as io;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:path/path.dart' as p;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'package:clash_sing_app/src/common/sing_box_providers.dart';

part 'windows_service_vm.g.dart';

/// Windows 端 `clash_sing_service` 系统服务的状态查询与生命周期管理。
///
/// - 非 Windows 平台 [build] 短路返回 [WindowsServiceStatus.unsupported]，不调用 helper。
/// - `keepAlive: true`：状态常驻，多处 watch 共享同一次结果
///   （与原 common 手写 `FutureProvider` 的非常驻销毁语义一致）。
/// - 主动重测用 [refresh]；安装服务用 [install]。
@Riverpod(keepAlive: true)
class WindowsServiceVM extends _$WindowsServiceVM {
  @override
  Future<WindowsServiceStatus> build() async {
    if (!io.Platform.isWindows) return WindowsServiceStatus.unsupported;
    return _query();
  }

  Future<WindowsServiceStatus> _query() {
    return ref.read(flutterSingBoxProvider).queryServiceStatus();
  }

  /// 主动刷新服务状态：重置为 loading 再重新查询。
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_query);
  }

  /// 安装 Windows 系统服务；成功后刷新状态。
  ///
  /// 返回插件层 [FlutterSingBox.installService] 的结果（true 表示安装流程跑通）。
  Future<bool> install() async {
    final ok = await ref
        .read(flutterSingBoxProvider)
        .installService(_buildHelperConfig());
    if (ok) {
      await refresh();
    }
    return ok;
  }

  /// 构造安装服务所需的 [HelperConfig]，路径基于可执行文件同目录。
  HelperConfig _buildHelperConfig() {
    return HelperConfig(
      helperServiceName: windowsServiceName,
      helperServiceDisplayName: windowsServiceDisplayName,
      helperServiceDescription: windowsServiceDescription,
      singBoxExecute: p.join(_workingDir, 'sing-box.exe'),
      singBoxConfig: p.join(_workingDir, 'sing-box-config.json'),
      singBoxPort: 0,
    );
  }
}

/// 可执行文件同目录（helper.exe / sing-box.exe 所在路径）；非 Windows 返回空串。
String get _workingDir =>
    io.Platform.isWindows ? p.dirname(io.Platform.resolvedExecutable) : '';
```

- [ ] **Step 2: 生成 `.g.dart`**

Run: `dart run build_runner build --delete-conflicting-outputs`
Expected: 输出末尾出现 `Succeeded after ...s with ... outputs`，并在 `lib/src/vm/` 下生成 `windows_service_vm.g.dart`（内含 `windowsServiceVMProvider` 与 `_$WindowsServiceVM` 基类）。

- [ ] **Step 3: 静态校验**

Run: `flutter analyze lib/src/vm/windows_service_vm.dart`
Expected: `No issues found`。若报 `_$WindowsServiceVM` 未定义，回到 Step 2 确认 build_runner 成功。

- [ ] **Step 4: 提交**

```bash
git add lib/src/vm/windows_service_vm.dart lib/src/vm/windows_service_vm.g.dart
git commit -m "feat(windows): 新增 WindowsServiceVM 承载服务状态查询与安装"
```

---

### Task 2: 切换消费端到新 provider

**Files:**
- Modify: `lib/src/ui/home/mobile/home_page_mobile.dart:3`（import）
- Modify: `lib/src/ui/home/mobile/home_page_mobile.dart:39`（provider 名）

**Interfaces:**
- Consumes: Task 1 产出的 `windowsServiceVMProvider`。
- Produces: 无（仅改引用，不改对外行为）。

- [ ] **Step 1: impact 分析（CLAUDE.md 强制）**

调用 GitNexus: `mcp__gitnexus__context({name: "windowsServiceStatusProvider"})` 与 `mcp__gitnexus__impact({target: "windowsServiceStatusProvider", direction: "upstream"})`。
Expected: 直接调用方仅 `home_page_mobile.dart`（与手动 grep 一致）。若出现 HIGH/CRITICAL 或额外调用方，**暂停并报告**。

- [ ] **Step 2: 改 import**

将 `lib/src/ui/home/mobile/home_page_mobile.dart:3`：

```dart
import 'package:clash_sing_app/src/common/windows_service_providers.dart';
```

改为：

```dart
import 'package:clash_sing_app/src/vm/windows_service_vm.dart';
```

- [ ] **Step 3: 改 provider 名**

将 `lib/src/ui/home/mobile/home_page_mobile.dart:38-39` 处 `ref.listen` 的第一个参数由 `windowsServiceStatusProvider` 改为 `windowsServiceVMProvider`（`ref.listen<AsyncValue<WindowsServiceStatus>>` 类型注解与回调逻辑**不变**，因为新 provider 同样暴露 `AsyncValue<WindowsServiceStatus>`）。

- [ ] **Step 4: 静态校验**

Run: `flutter analyze lib/src/ui/home/mobile/home_page_mobile.dart`
Expected: `No issues found`。若报 `windowsServiceStatusProvider` 未定义（旧名残留），回到 Step 3 排查。

- [ ] **Step 5: detect_changes（CLAUDE.md 强制）**

调用 GitNexus: `mcp__gitnexus__detect_changes({scope: "unstaged"})`。
Expected: 受影响符号仅限 `home_page_mobile.dart` 内；无预期外的执行流受影响。

- [ ] **Step 6: 提交**

```bash
git add lib/src/ui/home/mobile/home_page_mobile.dart
git commit -m "refactor(home): 首页改用 WindowsServiceVM 替代旧 status provider"
```

---

### Task 3: 删除旧 common 文件

**Files:**
- Delete: `lib/src/common/windows_service_providers.dart`

**Interfaces:**
- Consumes: Task 2 已让全工程不再 import 该文件。
- Produces: 无。

- [ ] **Step 1: 复核零引用**

Run（在项目根）: `flutter analyze lib/`
Expected: 无 `windowsServiceStatusProvider` / `getWorkingDir` / `windows_service_providers` 的 `undefined` 报错（证明无悬空引用）。若仍有引用，先修掉再继续。

- [ ] **Step 2: 删除文件**

Run: `Remove-Item lib/src/common/windows_service_providers.dart`
（Bash 环境：`rm lib/src/common/windows_service_providers.dart`）

- [ ] **Step 3: 全量静态校验**

Run: `flutter analyze`
Expected: `No issues found`（全工程）。

- [ ] **Step 4: detect_changes**

调用 GitNexus: `mcp__gitnexus__detect_changes({scope: "unstaged"})`。
Expected: 仅文件删除；无执行流回归。

- [ ] **Step 5: 提交**

```bash
git add -A lib/src/common/windows_service_providers.dart
git commit -m "refactor(windows): 移除已废弃的 windows_service_providers.dart"
```

---

### Task 4: 端到端验证

**Files:** 无（仅验证）。

- [ ] **Step 1: 全工程分析回归**

Run: `flutter analyze`
Expected: `No issues found`。

- [ ] **Step 2: 端到端运行（Windows 宿主）**

Run: `flutter run -d windows`
Expected:
- App 启动正常。
- 首页在服务未安装时仍按原逻辑弹一次"服务未安装"提示对话框（验证 `windowsServiceVMProvider` 与 `ref.listen` 链路通）。
- 若手头有可调用 `install()` 的入口（本轮 UI 未挂按钮时可跳过此项），确认 `install` 后状态刷新为 `running`/`stopped`。

- [ ] **Step 3: 终局 detect_changes**

调用 GitNexus: `mcp__gitnexus__detect_changes({scope: "unstaged"})`，并与 `main` 对比：`mcp__gitnexus__detect_changes({scope: "compare", base_ref: "main"})`。
Expected: 受影响范围与预期一致（新 vm 文件、home_page_mobile 引用、删除 common 旧文件）。

---

## Self-Review

**Spec coverage:**
- 「新建 WindowsServiceVM（状态查询 + install）」→ Task 1。
- 「getWorkingDir 迁为私有 _workingDir」→ Task 1 代码内 `_workingDir`。
- 「删除 common 旧文件」→ Task 3。
- 「消费端切换、签名兼容」→ Task 2。
- 「build_runner」→ Task 1 Step 2。
- 非目标（uninstall / 不动代理启停 / 不动 sing_box_providers）→ Global Constraints。

**Placeholder scan:** 无 TBD/TODO；每个代码步骤含完整代码、每个校验步骤含精确命令与期望输出。

**Type consistency:**
- provider 名全程 `windowsServiceVMProvider`（Task 1 产出 ↔ Task 2 消费）。
- 类型 `AsyncValue<WindowsServiceStatus>` 在产出端与消费端一致。
- `HelperConfig` 6 个字段与插件层定义（`helperServiceName` / `helperServiceDisplayName` / `helperServiceDescription` / `singBoxExecute` / `singBoxConfig` / `singBoxPort`）逐字对应。
- 行为保真：`@Riverpod(keepAlive: true)` 对齐原手写 FutureProvider 的常驻语义。
