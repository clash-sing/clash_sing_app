# Windows 开机自启 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 让 Windows 用户可在设置页打开「开机自启」开关，登录 Windows 后 App 自动启动（停在首页，不自动连接）。

**Architecture:** 纯 app 层。新增 `AutoStartService` 单例，用 `win32` 底层 FFI 读写注册表 `HKCU\…\Run` 的 `ClashSing` 值（与 `flutter_sing_box` 插件 `SystemProxyService` 同款 FFI）。注册表既是机制也是权威状态——开关 `value` 直接读注册表，不另存 MMKV。设置页「桌面」分组追加一个仅 Windows 的 `SwitchListTile`。

**Tech Stack:** Flutter / Dart, `win32: ^6.3.0` + `ffi`(纯 Dart 包), MMKV(不动), `flutter gen-l10n`。

## Global Constraints

- 代码注释与 Git commit 消息使用**简体中文**（项目全局约定）。
- **仅 Windows** 执行真实注册表操作；非 Windows 平台 `isEnabled` 恒 `false`、`enable/disable` 空操作。
- `win32: ^6.3.0` + `ffi`，纯 Dart 包，无 native 编译，与锁定的 `mmkv`/`mmkv_win32` 2.4.0 **无冲突**。
- **不动** `flutter_sing_box` 插件、**不动** `clash_sing_service`（本功能纯 app 层）。
- 注册表为开关权威状态，**不新增 `SettingsStorage`/MMKV 字段**。
- App 自启后**停在首页、不自动连接**（本期范围）。
- 所有 `win32` FFI 调用以 `flutter_sing_box/lib/src/windows/system_proxy_service.dart` 已验证用法为参照；签名以 `win32` 6.3.0 实际为准。
- 生成的 `*.g.dart` / `lib/generated/` 不可手改（本计划无 `*.g.dart` 改动；`generated/` 由 `flutter gen-l10n` 重生成）。

---

## File Structure

| 文件 | 操作 | 职责 |
|---|---|---|
| `pubspec.yaml` | 修改 | 新增 `win32` + `ffi` 依赖 |
| `lib/src/desktop/auto_start_service.dart` | 新建 | `AutoStartApplier` 接口、`AutoStartService` 单例、`_WindowsAutoStartApplier`(win32 FFI) |
| `test/desktop/auto_start_service_test.dart` | 新建 | 用 fake applier 单测平台守卫 / enable·disable / best-effort 不抛 |
| `lib/l10n/app_zh.arb` | 修改 | 新增 `launchAtLoginTitle` / `launchAtLoginSubtitle`（模板） |
| `lib/l10n/app_en.arb` | 修改 | 同上（英文） |
| `lib/l10n/app_zh_Hant.arb` | 修改 | 同上（繁体） |
| `lib/generated/*` | 重生成 | `flutter gen-l10n` |
| `lib/src/ui/settings/mobile/settings_page_mobile.dart` | 修改 | 「桌面」分组追加 Windows-only `SwitchListTile` + import |

---

## Task 1: AutoStartService + win32/ffi 依赖 + 单测

**Files:**
- Modify: `pubspec.yaml`
- Create: `lib/src/desktop/auto_start_service.dart`
- Test: `test/desktop/auto_start_service_test.dart`

**Interfaces:**
- Consumes: `package:win32/win32.dart`、`package:ffi/ffi.dart`、`dart:ffi`、`dart:io`(仅 `io.Platform.resolvedExecutable`)、`package:flutter/foundation.dart`(`debugPrint`)、`package:flutter/foundation.dart`(`@visibleForTesting`)、`flutter_test`(测试)
- Produces: `AutoStartService.instance` 单例（`bool get isEnabled`、`Future<void> enable()`、`Future<void> disable()`），供 Task 3 的 UI 直接调用。`AutoStartApplier` 抽象（`bool valueExists()`、`Future<void> write(String exePath)`、`Future<void> remove()`）供测试注入。

**对 spec §4.1 的可测性增强（实现细节）：** `AutoStartService` 改为**构造注入** `bool Function() isWindows`(默认 `io.Platform.isWindows`) 与 `AutoStartApplier? applier`(默认真实实现)；单例 `AutoStartService.instance` 用默认值，测试用 `AutoStartService(isWindows: ..., applier: ...)` 构造临时实例。语义与 spec 完全一致（非 Windows 空操作、best-effort），只是把判定点做成可注入以便在任何 CI 宿主单测两分支。

- [ ] **Step 1: 加 win32 + ffi 依赖**

修改 `pubspec.yaml` 的 `dependencies:` 区块（在 `window_manager: ^0.5.2` 下方追加两行）：

```yaml
  window_manager: ^0.5.2
  win32: ^6.3.0
  ffi: ^2.1.0
```

- [ ] **Step 2: 拉取依赖，确认与 mmkv 2.4.0 锁定无冲突**

Run: `flutter pub get`
Expected: 成功；输出中 `win32` 与 `ffi` 解析到版本，`mmkv` / `mmkv_win32` 仍为 2.4.0（无版本冲突告警）。

- [ ] **Step 3: 写失败测试（fake applier + 平台守卫 + best-effort）**

Create `test/desktop/auto_start_service_test.dart`：

```dart
import 'package:clash_sing_app/src/desktop/auto_start_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// 记录调用、可注入异常的假 applier。
class _FakeApplier implements AutoStartApplier {
  _FakeApplier({this.exists = false, this.error});
  bool exists;
  Object? error;
  String? writtenPath;
  int removeCalls = 0;

  void _maybeThrow() {
    if (error != null) throw error!;
  }

  @override
  bool valueExists() {
    _maybeThrow();
    return exists;
  }

  @override
  Future<void> write(String exePath) async {
    _maybeThrow();
    writtenPath = exePath;
  }

  @override
  Future<void> remove() async {
    _maybeThrow();
    removeCalls++;
  }
}

void main() {
  group('AutoStartService 非 Windows', () {
    test('isEnabled 恒为 false 且不触碰 applier', () {
      final fake = _FakeApplier(exists: true);
      final svc = AutoStartService(isWindows: () => false, applier: fake);
      expect(svc.isEnabled, isFalse);
    });

    test('enable/disable 均为空操作，不写不删', () async {
      final fake = _FakeApplier();
      final svc = AutoStartService(isWindows: () => false, applier: fake);
      await svc.enable();
      await svc.disable();
      expect(fake.writtenPath, isNull);
      expect(fake.removeCalls, 0);
    });
  });

  group('AutoStartService Windows', () {
    test('isEnabled 反映 applier.valueExists', () {
      final on = AutoStartService(
          isWindows: () => true, applier: _FakeApplier(exists: true));
      final off = AutoStartService(
          isWindows: () => true, applier: _FakeApplier(exists: false));
      expect(on.isEnabled, isTrue);
      expect(off.isEnabled, isFalse);
    });

    test('enable 写入用双引号包裹的 exe 路径', () async {
      final fake = _FakeApplier();
      final svc = AutoStartService(isWindows: () => true, applier: fake);
      await svc.enable();
      // 防止路径含空格被 Run 键错误解析：外层必须有双引号。
      expect(fake.writtenPath, isNotNull);
      expect(fake.writtenPath!.startsWith('"'), isTrue);
      expect(fake.writtenPath!.endsWith('"'), isTrue);
    });

    test('disable 调用 applier.remove', () async {
      final fake = _FakeApplier();
      final svc = AutoStartService(isWindows: () => true, applier: fake);
      await svc.disable();
      expect(fake.removeCalls, 1);
    });
  });

  group('AutoStartService best-effort', () {
    test('applier 抛异常时 enable 不抛', () async {
      final svc = AutoStartService(
          isWindows: () => true,
          applier: _FakeApplier(error: StateError('boom')));
      await expectLater(svc.enable(), completes);
    });

    test('applier 抛异常时 disable 不抛', () async {
      final svc = AutoStartService(
          isWindows: () => true,
          applier: _FakeApplier(error: StateError('boom')));
      await expectLater(svc.disable(), completes);
    });

    test('applier 抛异常时 isEnabled 返回 false 且不抛', () {
      final svc = AutoStartService(
          isWindows: () => true,
          applier: _FakeApplier(error: StateError('boom')));
      expect(svc.isEnabled, isFalse);
    });
  });
}
```

- [ ] **Step 4: 运行测试，确认编译失败（类不存在）**

Run: `flutter test test/desktop/auto_start_service_test.dart`
Expected: FAIL / 编译错误——`auto_start_service.dart` 不存在，`AutoStartService` / `AutoStartApplier` 未定义。

- [ ] **Step 5: 实现 AutoStartService + AutoStartApplier + _WindowsAutoStartApplier**

Create `lib/src/desktop/auto_start_service.dart`：

```dart
import 'dart:ffi';
import 'dart:io' as io;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:win32/win32.dart';

/// 注册表读写的抽象接口，便于注入单测（同插件 SystemProxyApplier 思路）。
abstract class AutoStartApplier {
  /// 自启项是否存在于注册表 Run 键。
  bool valueExists();

  /// 写入自启项（exePath 已含必要引号）。
  Future<void> write(String exePath);

  /// 删除自启项（不存在视作成功）。
  Future<void> remove();
}

/// Windows「开机自启」服务：在 `HKCU\…\Run` 读写名为 `ClashSing` 的值。
///
/// - 注册表既是机制也是**权威状态**：[isEnabled] 直接查注册表，不另存 MMKV，
///   保证开关与系统真实状态始终一致（外部用任务管理器/regedit 改动后自动校准）。
/// - 非 Windows：[isEnabled] 恒 `false`，[enable]/[disable] 空操作。
/// - best-effort：FFI 异常仅 `debugPrint`，不抛、不阻断 UI。
///
/// 单例通过 [instance] 访问；测试用构造函数注入 [isWindows] / [applier]。
class AutoStartService {
  AutoStartService({bool Function()? isWindows, AutoStartApplier? applier})
      : _isWindows = isWindows ?? _defaultIsWindows,
        _injectedApplier = applier;

  static bool _defaultIsWindows() => io.Platform.isWindows;

  /// 单例：使用真实平台判定与真实 FFI applier。
  static final AutoStartService instance = AutoStartService();

  final bool Function() _isWindows;
  final AutoStartApplier? _injectedApplier;

  AutoStartApplier get _applier =>
      _injectedApplier ?? _WindowsAutoStartApplier();

  /// 当前是否已注册开机自启：直接查注册表（权威状态）。
  bool get isEnabled {
    if (!_isWindows()) return false;
    try {
      return _applier.valueExists();
    } catch (e) {
      debugPrint('查询开机自启状态失败: $e');
      return false;
    }
  }

  /// 启用开机自启：向 Run 键写入用双引号包裹的 exe 路径。
  Future<void> enable() async {
    if (!_isWindows()) return;
    try {
      // 外层加双引号，防止 exe 路径含空格时被 Run 键错误解析。
      await _applier.write('"${io.Platform.resolvedExecutable}"');
    } catch (e) {
      debugPrint('启用开机自启失败: $e');
    }
  }

  /// 关闭开机自启：删除 Run 键中的值。
  Future<void> disable() async {
    if (!_isWindows()) return;
    try {
      await _applier.remove();
    } catch (e) {
      debugPrint('关闭开机自启失败: $e');
    }
  }
}

/// Windows 注册表实现：操作
/// `HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Run` 下的 `ClashSing` 值。
///
/// FFI 写法对照 `flutter_sing_box/lib/src/windows/system_proxy_service.dart`
/// 已验证用法；签名以 `win32` 6.3.0 为准。
class _WindowsAutoStartApplier implements AutoStartApplier {
  static const _runKey =
      'SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Run';
  static const _valueName = 'ClashSing';

  @override
  bool valueExists() {
    return using((arena) {
      final handle = arena<Pointer>();
      final subKey = arena.pcwstr(_runKey);
      if (RegOpenKeyEx(HKEY_CURRENT_USER, subKey, 0, KEY_QUERY_VALUE, handle) !=
          ERROR_SUCCESS) {
        return false; // Run 键不存在 → 自启项必不存在
      }
      final hKey = HKEY(handle.value);
      try {
        final name = arena.pcwstr(_valueName);
        final typePtr = arena<Uint32>();
        final lenPtr = arena<Uint32>()..value = 0;
        // 先以 lpData=null 询问，返回码判存在性：
        // ERROR_SUCCESS=存在；ERROR_FILE_NOT_FOUND(2) 等其它均视为不存在。
        final ret =
            RegQueryValueEx(hKey, name, nullptr, typePtr, nullptr, lenPtr);
        return ret == ERROR_SUCCESS;
      } finally {
        RegCloseKey(hKey);
      }
    });
  }

  @override
  Future<void> write(String exePath) async {
    using((arena) {
      final handle = arena<Pointer>();
      final subKey = arena.pcwstr(_runKey);
      if (RegOpenKeyEx(HKEY_CURRENT_USER, subKey, 0, KEY_SET_VALUE, handle) !=
          ERROR_SUCCESS) {
        return; // 打不开则放弃（best-effort，调用方已 try/catch）
      }
      final hKey = HKEY(handle.value);
      try {
        _setString(hKey, arena.pcwstr(_valueName), exePath, arena);
      } finally {
        RegCloseKey(hKey);
      }
    });
  }

  @override
  Future<void> remove() async {
    using((arena) {
      final handle = arena<Pointer>();
      final subKey = arena.pcwstr(_runKey);
      if (RegOpenKeyEx(HKEY_CURRENT_USER, subKey, 0, KEY_SET_VALUE, handle) !=
          ERROR_SUCCESS) {
        return;
      }
      final hKey = HKEY(handle.value);
      try {
        RegDeleteValue(hKey, arena.pcwstr(_valueName));
      } finally {
        RegCloseKey(hKey);
      }
    });
  }

  /// 写 REG_SZ 字符串值，对照插件 SystemProxyService._setString。
  void _setString(HKEY hKey, PCWSTR name, String value, Arena arena) {
    final valuePtr = arena.pcwstr(value);
    // 含末尾 NUL 的字节数（UTF-16，每 code unit 2 字节）。
    final bytes = (value.length + 1) * sizeOf<Uint16>();
    RegSetValueEx(hKey, name, REG_SZ, valuePtr.cast<Uint8>(), bytes);
  }
}
```

- [ ] **Step 6: 运行测试，确认全绿**

Run: `flutter test test/desktop/auto_start_service_test.dart`
Expected: PASS（全部 8 个测试）。若 `win32` 6.3.0 的 `RegQueryValueEx` / `RegDeleteValue` 强类型签名与上述略有差异（如某参数应为 `int` 而非 `HKEY`、或需 `.handle` 取值），按编译器提示微调 `_WindowsAutoStartApplier` 对应调用——参照 `flutter_sing_box/lib/src/windows/system_proxy_service.dart` 的同款调用形态。单测用 fake applier、不触达 FFI，不受影响。

- [ ] **Step 7: 提交**

```bash
git add pubspec.yaml pubspec.lock lib/src/desktop/auto_start_service.dart test/desktop/auto_start_service_test.dart
git commit -m "feat(desktop): 新增 AutoStartService 实现 Windows 开机自启注册表读写"
```

---

## Task 2: i18n 新增 launchAtLogin 文案

**Files:**
- Modify: `lib/l10n/app_zh.arb`（模板）、`lib/l10n/app_en.arb`、`lib/l10n/app_zh_Hant.arb`
- Regenerate: `lib/generated/*`

**Interfaces:**
- Consumes: 无
- Produces: `S.of(context).launchAtLoginTitle` / `S.of(context).launchAtLoginSubtitle`（供 Task 3 UI 使用）

- [ ] **Step 1: 在中文模板 `app_zh.arb` 追加两个 key**

在 `lib/l10n/app_zh.arb` 现有 `"minimizeToTraySubtitle"` 那行（约 :129）之后追加（注意 JSON 逗号）：

```json
  "minimizeToTraySubtitle": "关闭窗口时隐藏到系统托盘,后台继续运行",
  "launchAtLoginTitle": "开机自启",
  "launchAtLoginSubtitle": "登录 Windows 时自动启动本应用",
```

- [ ] **Step 2: 在英文 `app_en.arb` 追加对应翻译**

在 `lib/l10n/app_en.arb` 的 `"minimizeToTraySubtitle"` 行之后追加：

```json
  "launchAtLoginTitle": "Launch at Startup",
  "launchAtLoginSubtitle": "Launch this app automatically when you sign in to Windows",
```

- [ ] **Step 3: 在繁体 `app_zh_Hant.arb` 追加对应翻译**

在 `lib/l10n/app_zh_Hant.arb` 的 `"minimizeToTraySubtitle"` 行之后追加：

```json
  "launchAtLoginTitle": "開機自啟",
  "launchAtLoginSubtitle": "登入 Windows 時自動啟動本應用",
```

- [ ] **Step 4: 生成国际化代码**

Run: `flutter gen-l10n`
Expected: 无错误退出。`@` 占位项由 ARB 的 `@@locale` / `description` 自动处理；无需手改 `lib/generated/`。

- [ ] **Step 5: 验证生成产物包含新 key**

Run（PowerShell）: `Select-String -Path lib\generated\app_localizations.dart -Pattern 'launchAtLoginTitle'`
Expected: 命中（`String get launchAtLoginTitle` 抽象声明已生成）。

- [ ] **Step 6: 提交**

```bash
git add lib/l10n/app_zh.arb lib/l10n/app_en.arb lib/l10n/app_zh_Hant.arb lib/generated
git commit -m "feat(i18n): 新增 launchAtLogin 开机自启文案 (zh/en/zh-Hant)"
```

---

## Task 3: 设置页接线「开机自启」开关 + 端到端手工验证

**Files:**
- Modify: `lib/src/ui/settings/mobile/settings_page_mobile.dart`（顶部 import 区 + 「桌面」分组 children，约 :141-157）

**Interfaces:**
- Consumes: Task 1 的 `AutoStartService.instance`、Task 2 的 `S.of(context).launchAtLoginTitle` / `launchAtLoginSubtitle`

**GitNexus 前置：** 按 `CLAUDE.md` 约定，编辑 `_SettingsPageMobileState.build` 前先运行影响分析 `impact({target: "_SettingsPageMobileState", direction: "upstream"})` 并向用户报告 blast radius；该方法是设置页根 widget，预期 LOW 风险（无外部调用方，仅路由构造）。若返回 HIGH/CRITICAL 需先告知用户。

- [ ] **Step 1: 运行 GitNexus 影响分析**

调用 `mcp__gitnexus__impact`，`target: "_SettingsPageMobileState"`，`direction: "upstream"`。向用户报告直接调用方、受影响执行流、风险等级。确认 LOW 后继续。

- [ ] **Step 2: 新增 import**

在 `lib/src/ui/settings/mobile/settings_page_mobile.dart` 顶部 import 区（紧接 `import 'package:clash_sing_app/src/storage/settings_storage.dart';` 之前或之后，保持字母序均可）追加：

```dart
import 'package:clash_sing_app/src/desktop/auto_start_service.dart';
```

- [ ] **Step 3: 在「桌面」分组追加 Windows-only 开关**

定位现有「桌面」分组（约 :142-157，`header: S.of(context).desktopSection`），其 `children:` 当前只有 `minimizeToTray` 的 `SwitchListTile(...)`。在该 `SwitchListTile(...)` 闭合 `),` 之后、`children` 列表的 `]` 之前，插入：

```dart
                if (io.Platform.isWindows)
                  SwitchListTile(
                    title: Text(S.of(context).launchAtLoginTitle),
                    subtitle: Text(S.of(context).launchAtLoginSubtitle),
                    value: AutoStartService.instance.isEnabled,
                    onChanged: (value) async {
                      await (value
                          ? AutoStartService.instance.enable()
                          : AutoStartService.instance.disable());
                      setState(() {});
                    },
                  ),
```

> 文件已 `import 'dart:io' as io show Platform;`（:1-3），`io.Platform.isWindows` 可用，无需新增 dart:io import。

- [ ] **Step 4: 编译验证（debug）**

Run: `flutter build windows --debug`
Expected: 成功，无编译错误（确认 import、`AutoStartService.instance.isEnabled`、`S.of(context).launchAtLoginTitle` 均可解析）。

- [ ] **Step 5: 跑既有测试回归（确认未破坏设置页相关）**

Run: `flutter test`
Expected: 全部既有测试 PASS（含 `test/storage/settings_storage_test.dart` 与 Task 1 新增测试）。

- [ ] **Step 6: 运行 GitNexus 变更检测（提交前回归）**

调用 `mcp__gitnexus__detect_changes`（默认 `scope: "unstaged"`）。确认受影响符号与执行流仅限设置页渲染，无意外波及（如内核通信、路由）。

- [ ] **Step 7: 提交**

```bash
git add lib/src/ui/settings/mobile/settings_page_mobile.dart
git commit -m "feat(settings): Windows 桌面分组新增开机自启开关"
```

- [ ] **Step 8: 端到端手工验证（Windows release 构建）**

Run: `flutter run -d windows`（或 `flutter build windows` 后运行产物）。

逐项验证并记录结果：
1. 进入「设置」页 → 「桌面」分组内，「关闭时最小化到托盘」下方出现「开机自启」开关。
2. 开关当前状态与系统一致（首次应为关，除非此前已手动设过 `Run\ClashSing`）。
3. 拨开开关 → 打开 `regedit` → 定位 `HKEY_CURRENT_USER\SOFTWARE\Microsoft\Windows\CurrentVersion\Run` → 存在名为 `ClashSing` 的 `REG_SZ`，数据为用双引号包裹的 `clash_sing_app.exe` 全路径。
4. 拨关开关 → `ClashSing` 项消失。
5. 拨开开关 → 注销 Windows 重新登录（或重启）→ App 自动启动并显示首页，代理保持断开（需手动点连接）。
6. （外部校准）拨开开关后，用任务管理器「启动应用」页将该项禁用 → 回到 App 设置页 → 开关自动显示为关（证明注册表为权威来源）。
7. （路径空格，若装在含空格目录）确认 `Run` 键数据外层有双引号，自启不被截断。

Expected: 全部通过。任一项失败回到对应 Task 修正。

- [ ] **Step 9: 完成回归对比（可选，按 CLAUDE.md 约定）**

调用 `mcp__gitnexus__detect_changes({scope: "compare", base_ref: "main"})`，确认相对 main 的改动范围与本计划一致（仅设置页 + 新 service + i18n + 依赖）。

---

## Self-Review（计划作者已完成）

- **Spec 覆盖**：spec §1 目标 → Task 1+3；§2 决策（注册表权威/win32 FFI/不存 MMKV/仅 Windows）→ Task 1 Step5 代码 + Global Constraints；§4.1 AutoStartService → Task 1；§4.2 UI → Task 3；§4.3 依赖 → Task 1 Step1；§4.4 i18n → Task 2；§5 边界（非 Win/FFI 失败/路径空格/外部校准）→ Task 1 best-effort 代码 + Task 1 Step8 验证 6-7；§6 测试 → Task 1 单测 + Task 3 手工验证。无遗漏。
- **占位符**：无 TBD/TODO；FFI 代码块完整（`valueExists`/`write`/`remove`/`_setString` 均给出实现）；测试代码完整。
- **类型一致**：`AutoStartApplier.valueExists()/write(String)/remove()` 在接口、`_WindowsAutoStartApplier`、`_FakeApplier`、`AutoStartService._applier` 调用处签名一致；`AutoStartService(isWindows:, applier:)` 构造在测试与单例处一致；`AutoStartService.instance` 在 Task 1 定义、Task 3 使用一致；i18n key `launchAtLoginTitle/Subtitle` 在 Task 2 定义、Task 3 使用一致。
- **风险标注**：`win32` 6.3.0 `RegQueryValueEx`/`RegDeleteValue` 签名细节已在 Task 1 Step6 给出"按编译器提示微调、参照插件"的兜底（与 spec §8 一致）。
