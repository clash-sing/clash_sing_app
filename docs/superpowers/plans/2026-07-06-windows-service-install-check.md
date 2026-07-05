# Windows 服务安装状态检测 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让 `clash_sing_app` 在 Windows 端启动后能检测 `clash_sing_service` 的安装/运行状态，并通过 Riverpod provider 暴露给上层。

**Architecture:** 检测能力下沉到 `flutter_sing_box` 插件——新增 `queryServiceStatus()`：Windows 平台实现里先幂等生成 `helper.json`，再 `Process.run clash_sing_helper.exe status`，把 stdout 解析为 `WindowsServiceStatus` 枚举。App 层只新增一个 `windowsServiceStatusProvider`（FutureProvider）消费它。服务名等常量定义在插件层，App 复用。

**Tech Stack:** Dart / Flutter（插件 federated platform interface）、Riverpod 3.0（FutureProvider）、`dart:io`（Process.run）、`path`/`path_provider`（已有依赖，不新增）。

## Global Constraints

- **语言**：代码注释与 git commit 消息一律用**简体中文**。
- **两仓库、两默认分支**：`flutter_sing_box` 默认分支 `master`；`clash_sing_app` 默认分支 `main`（当前工作分支 `dev`）。每个 task 的 git 命令在**该 task 所属仓库目录**下执行。
- **path 依赖**：`clash_sing_app` 通过 `path: ../flutter_sing_box` 依赖插件，插件改动后 App 端立即生效，无需 pub publish。
- **GitNexus 合规（强制）**：修改任何现有 symbol 前，先用 GitNexus MCP 跑 `impact({target, direction:"upstream"})` 并确认 blast radius；提交前跑 `detect_changes()`。HIGH/CRITICAL 风险须先告知再继续。
- **依赖约束**：不引入新依赖。`path`、`path_provider`、`crypto`、`flutter_test` 均已在两仓库 pubspec 中。
- **helper 工作目录**：`p.dirname(io.Platform.resolvedExecutable)`（exe 同目录），与 sing-box.exe/libcronet.dll 一致。
- **生成文件不可手改**：本计划不触发 codegen，无 `*.g.dart` 改动。
- **SDK**：Dart `^3.11.0`，Flutter `>=3.41.0`。

## File Structure

**仓库 A：`flutter_sing_box`（主改动）**

| 文件 | 动作 | 职责 |
|------|------|------|
| `lib/src/constants/windows_service.dart` | Create | `WindowsServiceStatus` 枚举 + `fromHelperOutput` + 三个服务名常量（同主题聚合） |
| `lib/src/constants/index.dart` | Modify | 导出新文件 |
| `lib/flutter_sing_box_platform_interface.dart` | Modify | 新增 `queryServiceStatus()` 抽象方法 |
| `lib/flutter_sing_box_method_channel.dart` | Modify | override `queryServiceStatus()` → `unsupported`（Android/iOS 默认） |
| `lib/flutter_sing_box_windows.dart` | Modify | `init()` 增补释放 helper.exe；新增 `queryServiceStatus()` + `ensureHelperJson()` |
| `lib/flutter_sing_box.dart` | Modify | 门面转发 `queryServiceStatus()` |
| `pubspec.yaml` | Modify | flutter.assets 声明 `clash_sing_helper.exe` |
| `test/flutter_sing_box_test.dart` | Modify | Mock 补 `queryServiceStatus` override |
| `test/windows_service_test.dart` | Create | 测 `fromHelperOutput` + `ensureHelperJson` |

**仓库 B：`clash_sing_app`（消费）**

| 文件 | 动作 | 职责 |
|------|------|------|
| `lib/src/constants/app_constants.dart` | Modify | 删除三个迁入插件的服务名常量 |
| `lib/src/common/windows_service_providers.dart` | Create | `windowsServiceStatusProvider` |

> 说明：spec 中"枚举文件 windows_service_status.dart"与"服务名常量"在本计划合并为单个 `lib/src/constants/windows_service.dart`——同属"Windows 服务"主题，单一 import 拿全，职责更内聚。

---

## Task 1（flutter_sing_box）：`WindowsServiceStatus` 枚举 + 服务名常量 + 导出

**Files:**
- Create: `lib/src/constants/windows_service.dart`
- Modify: `lib/src/constants/index.dart`
- Test: `test/windows_service_test.dart`

**Interfaces:**
- Produces: `enum WindowsServiceStatus { notInstalled, stopped, running, unknown, error, unsupported }`；`WindowsServiceStatus.fromHelperOutput(String raw)`；`const windowsServiceName`；`const windowsServiceDisplayName`；`const windowsServiceDescription`。

- [ ] **Step 1: 写失败测试 `fromHelperOutput`**

新建 `test/windows_service_test.dart`：

```dart
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_sing_box/src/constants/windows_service.dart';

void main() {
  group('WindowsServiceStatus.fromHelperOutput', () {
    test('映射 helper 的已知返回值', () {
      expect(WindowsServiceStatus.fromHelperOutput('running'), WindowsServiceStatus.running);
      expect(WindowsServiceStatus.fromHelperOutput('stopped'), WindowsServiceStatus.stopped);
      expect(WindowsServiceStatus.fromHelperOutput('notInstalled'), WindowsServiceStatus.notInstalled);
      expect(WindowsServiceStatus.fromHelperOutput('unknown'), WindowsServiceStatus.unknown);
      expect(WindowsServiceStatus.fromHelperOutput('error'), WindowsServiceStatus.error);
    });

    test('未识别值（含空串）一律映射为 unknown', () {
      expect(WindowsServiceStatus.fromHelperOutput('whatever'), WindowsServiceStatus.unknown);
      expect(WindowsServiceStatus.fromHelperOutput(''), WindowsServiceStatus.unknown);
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

在 `flutter_sing_box` 目录运行：
```
flutter test test/windows_service_test.dart
```
Expected: 编译失败——`windows_service.dart` 不存在 / `WindowsServiceStatus` 未定义。

- [ ] **Step 3: 实现枚举与常量**

新建 `lib/src/constants/windows_service.dart`：

```dart
/// Windows 端 `clash_sing_service` 系统服务的可观测状态。
///
/// 取值与 `clash_sing_helper.exe status` 的 stdout 一一对应；
/// [unsupported] 表示当前平台非 Windows，不存在该服务概念。
enum WindowsServiceStatus {
  /// 服务未安装
  notInstalled,
  /// 服务已安装但未运行
  stopped,
  /// 服务运行中
  running,
  /// helper 返回 unknown，或 stdout 未识别
  unknown,
  /// 调用异常 / 超时 / helper.exe 缺失 / helper.json 生成失败
  error,
  /// 当前平台不是 Windows
  unsupported;

  /// 将 `clash_sing_helper.exe status` 的 stdout（调用方负责 trim）映射为枚举。
  /// 未识别值统一归为 [unknown]。
  static WindowsServiceStatus fromHelperOutput(String raw) {
    switch (raw) {
      case 'running':
        return WindowsServiceStatus.running;
      case 'stopped':
        return WindowsServiceStatus.stopped;
      case 'notInstalled':
        return WindowsServiceStatus.notInstalled;
      case 'unknown':
        return WindowsServiceStatus.unknown;
      case 'error':
        return WindowsServiceStatus.error;
      default:
        return WindowsServiceStatus.unknown;
    }
  }
}

/// Windows 系统服务名（与 `clash_sing_helper.exe` 注册的服务一致）。
const windowsServiceName = 'clash_sing_service';

/// Windows 系统服务展示名。
const windowsServiceDisplayName = 'Clash Sing Service';

/// Windows 系统服务描述。
const windowsServiceDescription = 'Clash Sing Service helps to launch Clash Sing core';
```

- [ ] **Step 4: 在 `lib/src/constants/index.dart` 末尾追加导出**

在文件末尾（`export 'rule_action.dart';` 之后）新增一行：

```dart
export 'windows_service.dart';
```

- [ ] **Step 5: 跑测试确认通过**

```
flutter test test/windows_service_test.dart
```
Expected: PASS（2 个 test）。

- [ ] **Step 6: Commit**

在 `flutter_sing_box` 目录：
```bash
git add lib/src/constants/windows_service.dart lib/src/constants/index.dart test/windows_service_test.dart
git commit -m "feat(windows): 新增 WindowsServiceStatus 枚举与服务名常量"
```

---

## Task 2（flutter_sing_box）：平台接口扩展 + 默认实现 + Mock + 门面

**Files:**
- Modify: `lib/flutter_sing_box_platform_interface.dart`
- Modify: `lib/flutter_sing_box_method_channel.dart`
- Modify: `lib/flutter_sing_box.dart`
- Modify: `test/flutter_sing_box_test.dart`

**Interfaces:**
- Consumes: `WindowsServiceStatus`（Task 1，已通过 `flutter_sing_box.dart` 的 constants 导出可见）。
- Produces: `FlutterSingBoxPlatform.queryServiceStatus() -> Future<WindowsServiceStatus>`；`FlutterSingBox.queryServiceStatus() -> Future<WindowsServiceStatus>`。

- [ ] **Step 1: 合规——对将被修改的 symbol 跑 impact**

用 GitNexus MCP：
```
impact({target: "FlutterSingBoxPlatform", direction: "upstream"})
impact({target: "FlutterSingBox", direction: "upstream"})
```
确认 blast radius（直接调用者主要是 `FlutterSingBox`、App 的 `flutterSingBoxProvider`）。LOW/MEDIUM 可继续；HIGH/CRITICAL 须先告知。

- [ ] **Step 2: 在抽象接口加方法**

在 `lib/flutter_sing_box_platform_interface.dart` 的 `getSingBoxVersion()` 抽象方法之后（`connectedStatusStream` 之前）插入：

```dart
  /// 查询 Windows 端 `clash_sing_service` 的安装/运行状态。
  ///
  /// 仅 Windows 平台实现真正执行（调用 clash_sing_helper.exe status）；
  /// 其他平台返回 [WindowsServiceStatus.unsupported]。
  Future<WindowsServiceStatus> queryServiceStatus() {
    throw UnimplementedError('queryServiceStatus() has not been implemented.');
  }
```

- [ ] **Step 3: MethodChannel 默认实现返回 unsupported**

在 `lib/flutter_sing_box_method_channel.dart` 的 `getSingBoxVersion()` override 之后插入：

```dart
  @override
  Future<WindowsServiceStatus> queryServiceStatus() async {
    // Android / iOS 等非 Windows 桌面平台走此默认实现，无该服务概念。
    return WindowsServiceStatus.unsupported;
  }
```

> 该类顶部已 `import 'flutter_sing_box.dart';`，`WindowsServiceStatus` 经其 constants 导出可见，无需新增 import。

- [ ] **Step 4: 门面转发**

在 `lib/flutter_sing_box.dart` 的 `getSingBoxVersion()` 方法之后插入：

```dart
  /// 查询 Windows 端 `clash_sing_service` 的安装/运行状态。
  Future<WindowsServiceStatus> queryServiceStatus() {
    return FlutterSingBoxPlatform.instance.queryServiceStatus();
  }
```

- [ ] **Step 5: 更新 Mock（implements 接口，必须 override 新方法）**

在 `test/flutter_sing_box_test.dart` 的 `MockFlutterSingBoxPlatform` 中，于 `getSingBoxVersion()` override 之后插入：

```dart
  @override
  Future<WindowsServiceStatus> queryServiceStatus() {
    throw UnimplementedError();
  }
```

- [ ] **Step 6: 跑现有测试确认未破坏**

在 `flutter_sing_box` 目录：
```
flutter test
```
Expected: 全部 PASS（含 `flutter_sing_box_test.dart` 的默认实例断言与 Task 1 的新测试）。

- [ ] **Step 7: Commit**

```bash
git add lib/flutter_sing_box_platform_interface.dart lib/flutter_sing_box_method_channel.dart lib/flutter_sing_box.dart test/flutter_sing_box_test.dart
git commit -m "feat(windows): 平台接口新增 queryServiceStatus，门面与默认实现就位"
```

---

## Task 3（flutter_sing_box）：声明 helper.exe asset + init 释放

**Files:**
- Modify: `pubspec.yaml`
- Modify: `lib/flutter_sing_box_windows.dart`

**Interfaces:**
- Consumes: `AssetUtil.copyAssetToDirectory`（已有，返回 `Future<bool>`）。
- Produces: `FlutterSingBoxWindows.init()` 增补释放 `clash_sing_helper.exe` 到 exe 同目录。

- [ ] **Step 1: 合规——对将被修改的 symbol 跑 impact**

```
impact({target: "FlutterSingBoxWindows", direction: "upstream"})
```
（直接调用者：`registerWith()` / dart_plugin_registrant。LOW 风险预期。）

- [ ] **Step 2: 在 pubspec 声明 clash_sing_helper.exe asset**

在 `pubspec.yaml` 的 `flutter.assets` 下，紧跟 `libcronet.dll` 条目之后新增：

```yaml
    - path: assets/windows/clash_sing_helper.exe
      platforms: [ windows ]
```

修改后该段应为：
```yaml
  assets:
    - assets/configs/
    - path: assets/windows/sing-box.exe
      platforms: [ windows ]
    - path: assets/windows/libcronet.dll
      platforms: [ windows ]
    - path: assets/windows/clash_sing_helper.exe
      platforms: [ windows ]
```

- [ ] **Step 3: 让 pubspec 变更生效**

```
flutter pub get
```
Expected: 依赖解析成功。

- [ ] **Step 4: 在 init() 增补释放 helper.exe**

修改 `lib/flutter_sing_box_windows.dart`，在 `init()` 内 libcronet 复制之后追加释放 helper.exe。将现有 `init()` 末尾：

```dart
    await AssetUtil.copyAssetToDirectory(
      assetPathLibcronet,
      p.dirname(io.Platform.resolvedExecutable),
    );
  }
```

替换为：

```dart
    await AssetUtil.copyAssetToDirectory(
      assetPathLibcronet,
      p.dirname(io.Platform.resolvedExecutable),
    );

    // 释放独立服务程序 clash_sing_helper.exe，供 queryServiceStatus 调用。
    const String assetPathHelper = '$assetBasePath/windows/clash_sing_helper.exe';
    final helperResult = await AssetUtil.copyAssetToDirectory(
      assetPathHelper,
      p.dirname(io.Platform.resolvedExecutable),
    );
    if (!helperResult) {
      throw Exception('复制 clash_sing_helper.exe 资源失败');
    }
  }
```

- [ ] **Step 5: 跑测试确认未破坏**

```
flutter test
```
Expected: 全部 PASS。

- [ ] **Step 6: Commit**

```bash
git add pubspec.yaml lib/flutter_sing_box_windows.dart
git commit -m "feat(windows): 声明并释放 clash_sing_helper.exe 资源"
```

---

## Task 4（flutter_sing_box）：ensureHelperJson + queryServiceStatus 实现

**Files:**
- Modify: `lib/flutter_sing_box_windows.dart`
- Modify: `test/windows_service_test.dart`

**Interfaces:**
- Consumes: `WindowsServiceStatus`（Task 1）、服务名常量（Task 1）、已释放的 helper.exe（Task 3）。
- Produces: `FlutterSingBoxWindows.queryServiceStatus() -> Future<WindowsServiceStatus>`；`@visibleForTesting Future<void> ensureHelperJson({String? dir})`。

- [ ] **Step 1: 合规——对将被修改的 symbol 跑 impact**

```
impact({target: "FlutterSingBoxWindows", direction: "upstream"})
```

- [ ] **Step 2: 写失败测试 `ensureHelperJson`**

在 `test/windows_service_test.dart` 顶部补 import：

```dart
import 'package:flutter_sing_box/flutter_sing_box_windows.dart';
```

在 `main()` 内追加新 group：

```dart
  group('FlutterSingBoxWindows.ensureHelperJson', () {
    late Directory tmp;

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('helper_json_test_');
    });

    tearDown(() async {
      if (await tmp.exists()) await tmp.delete(recursive: true);
    });

    test('helper.json 不存在时按规则生成', () async {
      await FlutterSingBoxWindows().ensureHelperJson(dir: tmp.path);

      final file = File(p.join(tmp.path, 'helper.json'));
      expect(await file.exists(), isTrue);

      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      expect(json['helperName'], windowsServiceName);
      expect(json['helperDisplayName'], windowsServiceDisplayName);
      expect(json['helperDescription'], windowsServiceDescription);
      expect(json['execute'], p.join(tmp.path, 'sing-box.exe'));
      expect(json['config'], p.join(tmp.path, 'sing-box-config.json'));
      expect(json['port'], 0);
    });

    test('helper.json 已存在时不覆盖（保护服务回写的 port）', () async {
      final file = File(p.join(tmp.path, 'helper.json'));
      await file.writeAsString('{"existing":"value","port":9999}');

      await FlutterSingBoxWindows().ensureHelperJson(dir: tmp.path);

      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      expect(json['existing'], 'value');
      expect(json['port'], 9999);
    });
  });
```

- [ ] **Step 3: 跑测试确认失败**

```
flutter test test/windows_service_test.dart
```
Expected: 编译失败——`ensureHelperJson` 未定义。

- [ ] **Step 4: 实现 ensureHelperJson 与 queryServiceStatus**

在 `lib/flutter_sing_box_windows.dart`：

(a) 顶部补 import（在现有 import 区追加 `dart:convert`，用于 `jsonEncode`）：
```dart
import 'dart:convert';
```
> `WindowsServiceStatus` 与服务名常量经文件已有的 `import 'package:flutter_sing_box/flutter_sing_box.dart';` 可见（constants 已被主 library re-export）；`File`/`Process`/`ProcessResult` 复用已有的 `import 'dart:io' as io;`，代码中以 `io.` 前缀引用；`@visibleForTesting` 由已有的 `import 'package:flutter/foundation.dart';` 提供。

(b) 在 `init()` 方法之后追加两个方法：

```dart
  /// 查询 Windows 端 `clash_sing_service` 的安装/运行状态。
  ///
  /// 流程：确保 helper.json 就绪 → 调用 clash_sing_helper.exe status
  /// → 解析 stdout。任何异常（超时、进程失败、文件缺失）一律返回 [error]。
  @override
  Future<WindowsServiceStatus> queryServiceStatus() async {
    try {
      await ensureHelperJson();

      final String exeDir = p.dirname(io.Platform.resolvedExecutable);
      final io.File helperExe = io.File(p.join(exeDir, 'clash_sing_helper.exe'));
      if (!await helperExe.exists()) {
        return WindowsServiceStatus.error;
      }

      final io.ProcessResult result = await io.Process.run(helperExe.path, ['status'])
          .timeout(const Duration(seconds: 5));
      return WindowsServiceStatus.fromHelperOutput(
        (result.stdout ?? '').toString().trim(),
      );
    } catch (_) {
      return WindowsServiceStatus.error;
    }
  }

  /// 确保 helper.exe 同目录下存在合法的 helper.json（status 命令的强依赖）。
  ///
  /// - 已存在则**不覆盖**（保护服务运行时回写的 port 字段）。
  /// - [dir] 仅用于测试注入；默认为 exe 同目录。
  @visibleForTesting
  Future<void> ensureHelperJson({String? dir}) async {
    final String directory = dir ?? p.dirname(io.Platform.resolvedExecutable);
    final io.File file = io.File(p.join(directory, 'helper.json'));
    if (await file.exists()) return;

    await file.parent.create(recursive: true);
    final Map<String, dynamic> config = <String, dynamic>{
      'execute': p.join(directory, 'sing-box.exe'),
      'config': p.join(directory, 'sing-box-config.json'),
      'helperName': windowsServiceName,
      'helperDisplayName': windowsServiceDisplayName,
      'helperDescription': windowsServiceDescription,
      'port': 0,
    };
    await file.writeAsString(jsonEncode(config));
  }
```

- [ ] **Step 5: 跑测试确认通过**

```
flutter test test/windows_service_test.dart
```
Expected: PASS（fromHelperOutput 2 个 + ensureHelperJson 2 个）。

- [ ] **Step 6: 跑全量测试**

```
flutter test
```
Expected: 全部 PASS。

- [ ] **Step 7: Commit**

```bash
git add lib/flutter_sing_box_windows.dart test/windows_service_test.dart
git commit -m "feat(windows): 实现 queryServiceStatus 与 ensureHelperJson"
```

---

## Task 5（flutter_sing_box）：合规回归验证

**Files:** 无源码改动（验证 + 可能的提交后回归）。

- [ ] **Step 1: detect_changes 对比默认分支**

在 `flutter_sing_box` 目录，用 GitNexus MCP：
```
detect_changes({scope: "compare", base_ref: "master"})
```
Expected: 受影响 symbol 限于 `FlutterSingBoxPlatform`、`FlutterSingBoxWindows`、`FlutterSingBox`、`MethodChannelFlutterSingBox`、新增 constants；无意外波及。若报 HIGH/CRITICAL 或非预期流程受影响，停下告知。

- [ ] **Step 2: 确认 git 工作区干净**

```
git status
```
Expected: nothing to commit, working tree clean（4 个 feat commit 已落）。

---

## Task 6（clash_sing_app）：删除旧常量 + 新建 provider

**Files:**
- Modify: `lib/src/constants/app_constants.dart`
- Create: `lib/src/common/windows_service_providers.dart`

**Interfaces:**
- Consumes: `FlutterSingBox.queryServiceStatus()`（Task 2/4）、`WindowsServiceStatus`（Task 1，经 `package:flutter_sing_box/flutter_sing_box.dart` 导出）、`flutterSingBoxProvider`（已有，[sing_box_providers.dart](../../../lib/src/common/sing_box_providers.dart)）。
- Produces: `windowsServiceStatusProvider`（`FutureProvider<WindowsServiceStatus>`）。

- [ ] **Step 1: 合规——确认旧常量无其他引用**

用 GitNexus MCP 或 Grep 确认 `windowsServiceName` / `windowsServiceDisplayName` / `windowsServiceDescription` 仅在 `app_constants.dart` 出现（无其他引用点）。已知 grep 结果：仅定义处，零引用。若执行时发现新引用，改为从插件 import 再删除定义。

- [ ] **Step 2: 删除 app_constants.dart 中迁入插件的三个常量**

修改 `lib/src/constants/app_constants.dart`，删除这三行：

```dart
const windowsServiceName = 'clash_sing_service';
const windowsServiceDisplayName = 'Clash Sing Service';
const windowsServiceDescription = 'Clash Sing Service helps to launch Clash Sing core';
```

删除后文件应为：
```dart
const appMethodChannel = 'com.cs.clash_sing_app_channel';
const double desktopBreakpoint = 720.0;
final ansiEscapeRegex = RegExp(r'\x1B\[[0-9;]*[A-Za-z]');
```

- [ ] **Step 3: 新建 provider 文件**

新建 `lib/src/common/windows_service_providers.dart`：

```dart
import 'dart:io' as io;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

import 'package:clash_sing_app/src/common/sing_box_providers.dart';

/// Windows 端 `clash_sing_service` 的安装/运行状态。
///
/// - 非 Windows 平台短路返回 [WindowsServiceStatus.unsupported]，不调用 helper。
/// - lazy：首次被 watch 时触发检测；状态常驻，多处 watch 共享同一次结果。
/// - 需重测时用 `ref.refresh(windowsServiceStatusProvider)`。
final windowsServiceStatusProvider =
    FutureProvider<WindowsServiceStatus>((ref) async {
  if (!io.Platform.isWindows) return WindowsServiceStatus.unsupported;
  return ref.watch(flutterSingBoxProvider).queryServiceStatus();
});
```

- [ ] **Step 4: 静态分析确认无破坏**

在 `clash_sing_app` 目录：
```
flutter analyze lib/src/constants/app_constants.dart lib/src/common/windows_service_providers.dart
```
Expected: No issues found。

- [ ] **Step 5: 跑现有测试确认未破坏**

```
flutter test
```
Expected: 现有测试全部 PASS（不新增 App 侧单测——provider 行为依赖平台与 helper，按 spec 走手动验证）。

- [ ] **Step 6: Commit**

在 `clash_sing_app` 目录（当前 `dev` 分支）：
```bash
git add lib/src/constants/app_constants.dart lib/src/common/windows_service_providers.dart
git commit -m "feat(windows): 新增 windowsServiceStatusProvider，移除已迁入插件的服务名常量"
```

---

## Task 7（clash_sing_app）：合规回归 + 手动验证

**Files:** 无源码改动。

- [ ] **Step 1: detect_changes 对比默认分支**

在 `clash_sing_app` 目录，用 GitNexus MCP：
```
detect_changes({scope: "compare", base_ref: "main"})
```
Expected: 受影响范围限于 `app_constants.dart` 删除项 + 新增 provider；无意外波及。

- [ ] **Step 2: 手动验证三态（Windows 实机）**

在 Windows 上 `flutter run -d windows`，在任意 widget 临时 watch provider 观察输出（验证后移除临时代码）：

1. **服务未安装**：以管理员执行 `clash_sing_helper.exe uninstall`（或确保从未安装）→ 重启 App → 状态为 `WindowsServiceStatus.notInstalled`。
2. **已安装未运行**：管理员执行 `clash_sing_helper.exe install`（会自动 start；再 `stop`）或安装后 `sc stop clash_sing_service` → 状态为 `stopped`。
3. **运行中**：安装并 `sc start clash_sing_service` → 状态为 `running`。

验证点：三种情况下 5s 内返回；重复 watch 不覆盖已存在 helper.json 的 port 字段（可查看 exe 同目录 `helper.json`）。

> 注：`install` 需要管理员权限且依赖合法 helper.json 的 `execute`/`config` 指向真实文件。本轮 `config` 指向的 `sing-box-config.json` 尚未生成——若需完整跑通 install/start，需先准备该配置；但**状态检测本身**（notInstalled/stopped）不依赖 config 文件真实存在。

- [ ] **Step 3: 确认 git 工作区干净**

```
git status
```
Expected: nothing to commit, working tree clean。
