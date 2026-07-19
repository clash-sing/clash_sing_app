# Windows CompanyName 改名 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把 Windows 端 `CompanyName` 从 `com.cs` 改为 `com.clashsing`，使运行时目录从 `%LocalAppData%\com.cs\clash_sing_app` 变为 `%LocalAppData%\com.clashsing\clash_sing_app`，并保持安装器（setup.iss）一致。

**Architecture:** 纯字符串替换，2 个文件 5 处。核心是 `windows/runner/Runner.rc` 的 `CompanyName` 字段（`path_provider_windows` 据此生成运行时目录），辅以 `setup.iss` 的发布者与卸载清理路径同步。不写任何运行时迁移逻辑（按 spec 的「不兼容老版本」策略）。

**Tech Stack:** Flutter (Windows runner) · Inno Setup 6.4+ · Git

## Global Constraints

- **目标值**：`com.clashsing`（保留 `com.<标识>` 两段结构，字母数字，无下划线/连字符）
- **不兼容老版本**：不写 MMKV 迁移、不处理老 `clash_sing_service`、setup.iss 不保留对 `com.cs` 的清理
- **AppId 不变**：[setup.iss:18](../../../setup.iss) `AppId={{ACFC5703-1448-4E23-8B9B-EBFA8342D267}` 保持原样（改了会被系统当成另一个应用，装出两份）
- **不动其他平台 `com.cs`**：Android `applicationId`、iOS/macOS `PRODUCT_BUNDLE_IDENTIFIER`、method channel 名均独立，不在本次范围
- **commit 消息**：简体中文，conventional commit 前缀
- **当前分支**：`dev`（clash_sing_app 默认分支为 main，但当前在 dev 分支开发，提交到 dev）
- **生成文件不可手改**：本次不涉及 `*.g.dart` / `*.freezed.dart`

## File Structure

| 文件 | 责任 | 本次改动 |
|------|------|----------|
| `windows/runner/Runner.rc` | Windows exe 的 PE 资源（版本信息、图标、清单） | L92 `CompanyName`、L96 `LegalCopyright` 文本 |
| `setup.iss` | Inno Setup 安装脚本 | L12 `MyAppPublisher`、L55 注释、L92 卸载清理路径 |

两文件职责清晰、相互独立，分两个任务提交。

---

### Task 1: Runner.rc — CompanyName 与 LegalCopyright 改名

**Files:**
- Modify: `windows/runner/Runner.rc:92`
- Modify: `windows/runner/Runner.rc:96`

**Interfaces:**
- Consumes: 无（静态资源）
- Produces: 打包后 exe 的 `VS_VERSION_INFO.CompanyName = com.clashsing`，被 `path_provider_windows` 读取以生成 `%LOCALAPPDATA%\com.clashsing\clash_sing_app`

- [ ] **Step 1: 改 L92 CompanyName**

把：
```rc
            VALUE "CompanyName", "com.cs" "\0"
```
改为：
```rc
            VALUE "CompanyName", "com.clashsing" "\0"
```

- [ ] **Step 2: 改 L96 LegalCopyright 文本**

把：
```rc
            VALUE "LegalCopyright", "Copyright (C) 2025 com.cs. All rights reserved." "\0"
```
改为：
```rc
            VALUE "LegalCopyright", "Copyright (C) 2025 com.clashsing. All rights reserved." "\0"
```

- [ ] **Step 3: 构建 Windows release 产物**

Run: `flutter build windows --release`
Expected: 构建成功，产物位于 `build\windows\x64\runner\Release\clash_sing_app.exe`

- [ ] **Step 4: 验证 exe 的 CompanyName**

Run（PowerShell）:
```powershell
(Get-Item "build\windows\x64\runner\Release\clash_sing_app.exe").VersionInfo.CompanyName
```
Expected: `com.clashsing`（若仍是 `com.cs`，说明 Runner.rc 未生效或构建缓存，执行 `flutter clean` 后重建）

- [ ] **Step 5: Commit**

```bash
git add windows/runner/Runner.rc
git commit -m "chore(windows): 规范化 Runner.rc CompanyName 为 com.clashsing"
```

---

### Task 2: setup.iss — 同步发布者、注释、卸载清理路径

**Files:**
- Modify: `setup.iss:12`
- Modify: `setup.iss:55`
- Modify: `setup.iss:92`

**Interfaces:**
- Consumes: 无
- Produces: 安装器版本信息 `VersionInfoCompany = com.clashsing`；卸载时清理 `%LocalAppData%\com.clashsing`（每个用户 profile）

**前置（重要）——setup.iss 工作区隔离:**

setup.iss 当前可能含与本次无关的图标路径/输出名改动（`SetupIconFile`、`OutputBaseFilename` 等，属于另一项 inno_bundle 解耦收尾工作）。执行本任务前，必须确保本次 commit **只含 `com.clashsing` 改名**：

- 若 setup.iss 有无关改动：先 `git stash push -- setup.iss`（或先提交那部分改动），完成本任务 commit 后再 `git stash pop`；
- 若 setup.iss 工作区已干净：直接开始。

- [ ] **Step 1: 改 L12 MyAppPublisher**

把：
```iss
#define MyAppPublisher "com.cs"
```
改为：
```iss
#define MyAppPublisher "com.clashsing"
```
（连带 [setup.iss:26](../../../setup.iss) `VersionInfoCompany={#MyAppPublisher}` 自动变为 `com.clashsing`，无需单独改）

- [ ] **Step 2: 改 L55 注释**

把：
```iss
; App 首次启动时由 flutter_sing_box 释放到 %LocalAppData%\com.cs\...，安装器无需也无法触及
```
改为：
```iss
; App 首次启动时由 flutter_sing_box 释放到 %LocalAppData%\com.clashsing\...，安装器无需也无法触及
```

- [ ] **Step 3: 改 L92 卸载清理路径**

把：
```iss
        Target := UsersDir + FindRec.Name + '\AppData\Local\com.cs';
```
改为：
```iss
        Target := UsersDir + FindRec.Name + '\AppData\Local\com.clashsing';
```
（**单纯替换**，按「不兼容老版本」策略不保留对 `com.cs` 的清理分支）

- [ ] **Step 4: 验证 setup.iss 编译通过**

Run:
```bash
iscc setup.iss
```
Expected: 编译成功，产物 `build\installer\ClashSing-Setup-1.3.0-x64.exe` 生成，无报错。
（若 `iscc` 不在 PATH，用完整路径：`& "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" setup.iss`）

- [ ] **Step 5: Commit**

```bash
git add setup.iss
git commit -m "chore(installer): setup.iss 同步发布者与卸载路径至 com.clashsing"
```

---

## 验收清单（人工，开发本机执行）

> 「不兼容老版本」策略下，本机若残留老 `com.cs` 目录或老 `clash_sing_service`，需先手动清理，否则新版首次运行可能命中老服务/老资产：

```powershell
# 1. 清理老服务（若存在）
sc.exe stop clash_sing_service
sc.exe delete clash_sing_service
# 2. 清理老目录（若存在）
Remove-Item -Recurse -Force "$env:LOCALAPPDATA\com.cs" -ErrorAction SilentlyContinue
```

然后：
1. 运行新版 App，确认 `%LOCALAPPDATA%\com.clashsing\clash_sing_app\` 生成，内含 `sing-box.exe` / `libcronet.dll` / `clash_sing_helper.exe`
2. 确认 MMKV 写入 `%LOCALAPPDATA%\com.clashsing\clash_sing_app\mmkv\`
3. 安装 `ClashSing-Setup-1.3.0-x64.exe` → 卸载 → 确认 `%LOCALAPPDATA%\com.clashsing` 被清理

## Self-Review

**1. Spec 覆盖：**
- Runner.rc L92 CompanyName → Task 1 Step 1 ✓
- Runner.rc L96 LegalCopyright → Task 1 Step 2 ✓
- setup.iss L12 MyAppPublisher → Task 2 Step 1 ✓
- setup.iss L55 注释 → Task 2 Step 2 ✓
- setup.iss L92 卸载路径 → Task 2 Step 3 ✓
- AppId 不变 → Global Constraints 明确，无任务改动它 ✓
- 不兼容策略（无迁移/无老服务处理）→ Global Constraints + Task 2 Step 3「单纯替换」+ 验收清单的手动清理说明 ✓
- 验证（构建检查 CompanyName、ISCC 编译、安装/卸载）→ Task 1 Step 4、Task 2 Step 4、验收清单 ✓

**2. 占位符扫描：** 无 TBD/TODO/"适当处理"等；每步含具体 before/after 代码或确切命令。✓

**3. 类型/命名一致性：** 全程使用 `com.clashsing`，无拼写漂移。✓

**4. TDD 适配说明：** 本次为静态资源字符串改动，无可写自动化单元测试的代码逻辑，故以「构建产物版本信息验证（Task 1 Step 4）+ 安装脚本编译验证（Task 2 Step 4）」替代失败测试先行，属对纯配置改动的合理适配。
