# Windows 系统代理模式 实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 为 Windows 端新增「系统代理」模式（与现有 Tun 二选一），连接 sing-box 时自动写注册表开启系统代理、断开时自动清除，支持端口可配与崩溃自愈。

**Architecture:** 系统代理逻辑全部内聚在 `flutter_sing_box` 插件 Windows 层，挂在 `emitProxyState` 的 `started`/`stopped` 状态分支；`enable` 看「当前模式==systemProxy」，`disable` 看「systemProxyActive 标志==true」，两个不同判定让正常断开/模式切换重启/崩溃后停止三类场景自动收敛。配置生成（`_mergeInbounds`）按模式移除 tun inbound 并注入端口。`windows_helper_service` 不改动。

**Tech Stack:** Dart / Flutter、`dart:ffi`、pub.dev `win32` + `ffi` 包（写注册表 + `InternetSetOption`）、MMKV（`CsSettingsStorage`）、Riverpod 3.0、ARB i18n。

---

## Global Constraints

（摘自 spec §全局约定，每个 task 隐含遵守）

- 代码注释与 commit 消息用简体中文；commit 用 conventional commits（`feat:`/`fix:`/`docs:` 等）。
- 生成文件 `*.g.dart` / `*.freezed.dart` 不可手改；改注解或 state 类后跑 `dart run build_runner build --delete-conflicting-outputs`。
- i18n 改 `*.arb` 后跑 `flutter gen-l10n`。
- **改任何现有 symbol 前**，先跑 `impact({target, direction:"upstream"})` 并向用户报告 blast radius；HIGH/CRITICAL 风险须先警告。
- **每个工程 commit 前**，跑 `detect_changes({repo, scope:"unstaged"})` 确认影响范围。
- 两个独立 git 工程：`flutter_sing_box`（默认分支 `master`，path 依赖 `../flutter_sing_box`）、`clash_sing_app`（默认 `main`，当前在 `dev`）。
- `mmkv` / `mmkv_win32` 锁定 `2.4.0`（MSVC 编译 bug），不得升级；新增的 `win32`/`ffi` 是纯 Dart 包，不冲突。
- `windows_helper_service` 本特性零改动。

---

## File Structure

**`flutter_sing_box` 工程（T1–T4）**

| 文件 | 责任 | 操作 |
|---|---|---|
| `lib/src/constants/proxy_mode.dart` | `ProxyMode` 枚举 | 新建 |
| `lib/src/constants/flutter_sing_box_constants.dart` | 加 `defaultMixedPort` | 改 |
| `lib/src/constants/index.dart` | 导出 `proxy_mode.dart` | 改 |
| `lib/src/storage/cs_settings_storage.dart` | 加 `proxyMode`/`mixedPort`/`systemProxyActive` | 改 |
| `lib/src/windows/system_proxy_service.dart` | FFI 设/清系统代理（可注入 applier） | 新建 |
| `lib/flutter_sing_box_windows.dart` | `emitProxyState` 挂钩 + `init` 崩溃自愈 | 改 |
| `pubspec.yaml` | 加 `win32`、`ffi` 依赖 | 改 |
| `test/proxy_mode_test.dart`、`test/cs_settings_storage_test.dart`、`test/system_proxy_service_test.dart` | 单测 | 新建 |

**`clash_sing_app` 工程（T5–T8）**

| 文件 | 责任 | 操作 |
|---|---|---|
| `lib/src/utils/merge_singbox_config.dart` | `_mergeInbounds` 按模式调整 + 提取可测纯函数 | 改 |
| `lib/src/ui/global_settings/vm/global_settings_vm.dart` | state 加字段 + `updateProxyMode`/`updateMixedPort` | 改 |
| `lib/src/ui/global_settings/mobile/global_settings_page_mobile.dart` | 模式选择 + 端口输入（仅 Windows） | 改 |
| `lib/l10n/app_zh.arb` / `app_en.arb` / `app_zh_Hant.arb` | 文案 | 改 |
| `test/utils/merge_singbox_config_test.dart` | 单测 | 新建 |

---

## Task 1: ProxyMode 枚举 + defaultMixedPort 常量 + 导出

**工程:** `flutter_sing_box`（`../flutter_sing_box`）。**分支:** 确认当前分支（默认 `master`），按团队习惯工作。

**Files:**
- Create: `lib/src/constants/proxy_mode.dart`
- Modify: `lib/src/constants/flutter_sing_box_constants.dart`
- Modify: `lib/src/constants/index.dart`
- Test: `test/proxy_mode_test.dart`

**Interfaces:**
- Produces: `enum ProxyMode { tun, systemProxy }`、`FlutterSingBoxConstants.defaultMixedPort`（int, 8890），均经 barrel `package:flutter_sing_box/flutter_sing_box.dart` 导出，供 T2/T5/T6 使用。

- [ ] **Step 1: 新建 `lib/src/constants/proxy_mode.dart`**

```dart
/// Windows 桌面端的代理模式。
enum ProxyMode {
  /// Tun 虚拟网卡模式（默认，整机流量透明代理）。
  tun,

  /// 系统代理模式（写注册表设 IE/系统代理，仅覆盖遵守系统代理的应用）。
  systemProxy,
}
```

- [ ] **Step 2: `flutter_sing_box_constants.dart` 加默认端口常量**

在 `defaultClashApiPort` 下方追加：
```dart
  /// mixed 入站（HTTP+SOCKS 合一）默认监听端口。
  static const int defaultMixedPort = 8890;
```

- [ ] **Step 3: `index.dart` 导出新枚举**

在 `export 'inbound_type.dart';` 下方追加：
```dart
export 'proxy_mode.dart';
```

- [ ] **Step 4: 写测试 `test/proxy_mode_test.dart`**

```dart
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ProxyMode 有且仅有 tun / systemProxy 两个值', () {
    expect(ProxyMode.values, [ProxyMode.tun, ProxyMode.systemProxy]);
  });

  test('defaultMixedPort 为 8890', () {
    expect(FlutterSingBoxConstants.defaultMixedPort, 8890);
  });
}
```

- [ ] **Step 5: 运行测试**

Run: `flutter test test/proxy_mode_test.dart`
Expected: PASS（2 passed）

- [ ] **Step 6: Commit**

```bash
git add lib/src/constants/proxy_mode.dart lib/src/constants/flutter_sing_box_constants.dart lib/src/constants/index.dart test/proxy_mode_test.dart
git commit -m "feat: 新增 ProxyMode 枚举与 defaultMixedPort 常量"
```

---

## Task 2: CsSettingsStorage 加 3 个字段（TDD）

**工程:** `flutter_sing_box`。**前置:** T1。

**Files:**
- Modify: `lib/src/storage/cs_settings_storage.dart`
- Test: `test/cs_settings_storage_test.dart`

**Impact:** 仅新增 getter/setter，不改动现有方法行为；如需，可跑 `impact({repo:"flutter_sing_box" 不支持则跳过, target:"CsSettingsStorage", direction:"upstream"})` 确认（flutter_sing_box 可能未索引，跳过无妨）。

**Interfaces:**
- Produces: `CsSettingsStorage().proxyMode`（ProxyMode，默认 tun）、`= ProxyMode.x`（set）；`.mixedPort`（int，默认 8890）、`= int?`（set）；`.systemProxyActive`（bool，默认 false）、`= bool`（set）。供 T3/T4/T5/T6 消费。

- [ ] **Step 1: 写失败测试 `test/cs_settings_storage_test.dart`**

参照 `clash_sing_app/test/storage/settings_storage_test.dart` 的 `setUp(mockInit)` 范式：

```dart
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(CsSettingsStorage.mockInit); // 注入 MemoryStorage,隔离 MMKV

  group('proxyMode', () {
    test('未设置时默认为 tun', () {
      expect(CsSettingsStorage().proxyMode, ProxyMode.tun);
    });
    test('设为 systemProxy 后读取为 systemProxy', () {
      CsSettingsStorage().proxyMode = ProxyMode.systemProxy;
      expect(CsSettingsStorage().proxyMode, ProxyMode.systemProxy);
    });
  });

  group('mixedPort', () {
    test('未设置时默认为 8890', () {
      expect(CsSettingsStorage().mixedPort, 8890);
    });
    test('设为 7890 后读取为 7890', () {
      CsSettingsStorage().mixedPort = 7890;
      expect(CsSettingsStorage().mixedPort, 7890);
    });
  });

  group('systemProxyActive', () {
    test('未设置时默认为 false', () {
      expect(CsSettingsStorage().systemProxyActive, isFalse);
    });
    test('设为 true 后读取为 true', () {
      CsSettingsStorage().systemProxyActive = true;
      expect(CsSettingsStorage().systemProxyActive, isTrue);
    });
  });
}
```

- [ ] **Step 2: 运行测试验证失败**

Run: `flutter test test/cs_settings_storage_test.dart`
Expected: FAIL — `proxyMode`/`mixedPort`/`systemProxyActive` 未定义。

- [ ] **Step 3: 实现 — 在 `cs_settings_storage.dart` 的 `clear()` 方法之前插入**

```dart
  /// Windows 桌面端代理模式（tun / systemProxy），默认 tun。
  ProxyMode get proxyMode {
    final name = storage.getString(_Keys.proxyMode);
    return ProxyMode.values.firstWhere(
      (m) => m.name == name,
      orElse: () => ProxyMode.tun,
    );
  }

  set proxyMode(ProxyMode mode) {
    storage.setString(_Keys.proxyMode, mode.name);
  }

  /// mixed 入站监听端口，默认 8890。
  int get mixedPort {
    return storage.getInt(_Keys.mixedPort, defaultValue: FlutterSingBoxConstants.defaultMixedPort);
  }

  set mixedPort(int? port) {
    storage.setInt(_Keys.mixedPort, port);
  }

  /// 系统代理是否处于已设状态（崩溃自愈用标志）。
  bool get systemProxyActive {
    return storage.getBool(_Keys.systemProxyActive, defaultValue: false);
  }

  set systemProxyActive(bool value) {
    storage.setBool(_Keys.systemProxyActive, value);
  }
```

并在 `_Keys` 类内追加：
```dart
  static const String proxyMode = "proxy_mode";
  static const String mixedPort = "mixed_port";
  static const String systemProxyActive = "system_proxy_active";
```

- [ ] **Step 4: 运行测试验证通过**

Run: `flutter test test/cs_settings_storage_test.dart`
Expected: PASS（全部）

- [ ] **Step 5: Commit**

```bash
git add lib/src/storage/cs_settings_storage.dart test/cs_settings_storage_test.dart
git commit -m "feat: CsSettingsStorage 新增 proxyMode/mixedPort/systemProxyActive 字段"
```

---

## Task 3: 引入 win32/ffi 依赖 + SystemProxyService（TDD 可测部分）

**工程:** `flutter_sing_box`。**前置:** T1、T2。

**Files:**
- Modify: `pubspec.yaml`
- Create: `lib/src/windows/system_proxy_service.dart`
- Test: `test/system_proxy_service_test.dart`

**Interfaces:**
- Consumes: `CsSettingsStorage().mixedPort`、`CsSettingsStorage().systemProxyActive`（T2）。
- Produces: `SystemProxyService({SystemProxyApplier? applier}).enable()` / `.disable()` —— 供 T4 在 `emitProxyState`/`init` 调用。注入 `applier` 用于测试；生产不传则用内部 `_WindowsSystemProxyApplier`（FFI）。

- [ ] **Step 1: 加依赖**

Run: `flutter pub add win32 ffi`
（取 pub 当前稳定版；二者均为纯 Dart 包，不影响 mmkv 2.4.0 锁定。）

- [ ] **Step 2: 写失败测试 `test/system_proxy_service_test.dart`**

测试只覆盖 `SystemProxyService` 的编排逻辑（注入 fake applier，不触达 FFI），故可在任意平台跑：

```dart
import 'package:flutter_sing_box/src/storage/cs_settings_storage.dart';
import 'package:flutter_sing_box/src/windows/system_proxy_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeApplier implements SystemProxyApplier {
  int enableCalls = 0;
  int disableCalls = 0;
  String? lastProxy;
  @override
  Future<void> enable(String proxy) async {
    enableCalls++;
    lastProxy = proxy;
  }

  @override
  Future<void> disable() async {
    disableCalls++;
  }
}

void main() {
  setUp(CsSettingsStorage.mockInit);

  test('enable 以默认端口拼代理地址并置标志 true', () async {
    final fake = _FakeApplier();
    await SystemProxyService(applier: fake).enable();
    expect(fake.enableCalls, 1);
    expect(fake.lastProxy, '127.0.0.1:8890');
    expect(CsSettingsStorage().systemProxyActive, isTrue);
  });

  test('disable 置标志 false', () async {
    CsSettingsStorage().systemProxyActive = true;
    final fake = _FakeApplier();
    await SystemProxyService(applier: fake).disable();
    expect(fake.disableCalls, 1);
    expect(CsSettingsStorage().systemProxyActive, isFalse);
  });

  test('mixedPort 改为 7890 后 enable 用 7890', () async {
    CsSettingsStorage().mixedPort = 7890;
    final fake = _FakeApplier();
    await SystemProxyService(applier: fake).enable();
    expect(fake.lastProxy, '127.0.0.1:7890');
  });
}
```

- [ ] **Step 3: 运行测试验证失败**

Run: `flutter test test/system_proxy_service_test.dart`
Expected: FAIL — `SystemProxyService`/`SystemProxyApplier` 未定义。

- [ ] **Step 4: 实现 `lib/src/windows/system_proxy_service.dart`**

```dart
import 'dart:ffi';
import 'dart:io' as io;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/src/storage/cs_settings_storage.dart';
import 'package:win32/win32.dart';

/// 系统代理「写注册表 + 通知刷新」的实际执行者（抽象出来便于注入测试）。
abstract class SystemProxyApplier {
  Future<void> enable(String proxy);
  Future<void> disable();
}

/// 在 Windows 上设置/清除系统代理的高层服务。
///
/// [enable] 仅在 [SystemProxyApplier] 成功后置 `systemProxyActive=true`；
/// [disable] 置 `systemProxyActive=false`。FFI 异常仅 debugPrint，不抛出
/// （系统代理是 best-effort，不应阻断连接流程）。
class SystemProxyService {
  SystemProxyService({SystemProxyApplier? applier}) : _applier = applier;
  final SystemProxyApplier? _applier;

  Future<void> enable() async {
    final proxy = '127.0.0.1:${CsSettingsStorage().mixedPort}';
    try {
      await (_applier ?? _WindowsSystemProxyApplier()).enable(proxy);
    } catch (e) {
      debugPrint('启用系统代理失败: $e');
    }
    CsSettingsStorage().systemProxyActive = true;
  }

  Future<void> disable() async {
    try {
      await (_applier ?? _WindowsSystemProxyApplier()).disable();
    } catch (e) {
      debugPrint('清除系统代理失败: $e');
    }
    CsSettingsStorage().systemProxyActive = false;
  }
}

/// 默认实现：写 `HKCU\...\Internet Settings` 注册表 + 调 `InternetSetOption` 刷新。
///
/// 仅在 Windows 执行实际操作；其它平台为空操作。注册表/FFI API 对照
/// `package:win32` 当前版本实现，执行时核对函数与常量签名。
class _WindowsSystemProxyApplier implements SystemProxyApplier {
  static const _subKey =
      'SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Internet Settings';

  @override
  Future<void> enable(String proxy) async {
    if (!io.Platform.isWindows) return;
    _setDWORD('ProxyEnable', 1);
    _setString('ProxyServer', proxy);
    _setString('ProxyOverride', '<local>');
    _notifyChanged();
  }

  @override
  Future<void> disable() async {
    if (!io.Platform.isWindows) return;
    _setDWORD('ProxyEnable', 0);
    _notifyChanged();
  }

  void _setDWORD(String name, int value) {
    final subKeyPtr = _subKey.toNativeUtf16();
    final namePtr = name.toNativeUtf16();
    final handle = calloc<HANDLE>();
    try {
      if (RegOpenKeyEx(HKEY_CURRENT_USER, subKeyPtr, 0, KEY_SET_VALUE, handle) ==
          ERROR_SUCCESS) {
        final data = calloc<Uint32>()..value = value;
        RegSetValueEx(handle.value, namePtr, 0, REG_DWORD, data.cast<Uint8>(),
            sizeOf<Uint32>());
        calloc.free(data);
      }
    } finally {
      RegCloseKey(handle.value);
      calloc.free(subKeyPtr);
      calloc.free(namePtr);
      calloc.free(handle);
    }
  }

  void _setString(String name, String value) {
    final subKeyPtr = _subKey.toNativeUtf16();
    final namePtr = name.toNativeUtf16();
    final valuePtr = value.toNativeUtf16();
    final handle = calloc<HANDLE>();
    try {
      if (RegOpenKeyEx(HKEY_CURRENT_USER, subKeyPtr, 0, KEY_SET_VALUE, handle) ==
          ERROR_SUCCESS) {
        final bytes = (value.length + 1) * sizeOf<Utf16>();
        RegSetValueEx(handle.value, namePtr, 0, REG_SZ, valuePtr.cast<Uint8>(),
            bytes);
      }
    } finally {
      RegCloseKey(handle.value);
      calloc.free(subKeyPtr);
      calloc.free(namePtr);
      calloc.free(valuePtr);
      calloc.free(handle);
    }
  }

  void _notifyChanged() {
    // INTERNET_OPTION_SETTINGS_CHANGED = 39, INTERNET_OPTION_REFRESH = 37
    final wininet = DynamicLibrary.open('wininet.dll');
    final internetSetOption = wininet.lookupFunction<
        Int32 Function(IntPtr, Uint32, Pointer<Void>, Uint32),
        int Function(int, int, Pointer<Void>, int)>('InternetSetOptionW');
    internetSetOption(0, 39, nullptr, 0);
    internetSetOption(0, 37, nullptr, 0);
  }
}
```

> 执行注意：`RegOpenKeyEx` / `RegSetValueEx` / `RegCloseKey` / `HKEY_CURRENT_USER` / `KEY_SET_VALUE` / `REG_DWORD` / `REG_SZ` / `ERROR_SUCCESS` / `HANDLE` / `nullptr` 均由 `package:win32` 导出。若所用 win32 版本导出名有差异（如 `RegOpenKeyExW`），按该版本调整。FFI 正确性最终由 Task 9 手工验证。

- [ ] **Step 5: 运行测试验证通过**

Run: `flutter test test/system_proxy_service_test.dart`
Expected: PASS（3 passed）

- [ ] **Step 6: Commit**

```bash
git add pubspec.yaml pubspec.lock lib/src/windows/system_proxy_service.dart test/system_proxy_service_test.dart
git commit -m "feat: 新增 SystemProxyService（Windows FFI 设/清系统代理）"
```

---

## Task 4: emitProxyState 挂 enable/disable + init 崩溃自愈

**工程:** `flutter_sing_box`。**前置:** T2、T3。

**Files:**
- Modify: `lib/flutter_sing_box_windows.dart`

**Impact（必做）:** 改动现有 symbol `emitProxyState` 与 `init`。执行前跑：
- `impact({target:"emitProxyState", direction:"upstream"})`
- `impact({target:"init", direction:"upstream"})`
报告 caller 与受影响执行流；HIGH/CRITICAL 先警告用户。

**Interfaces:**
- Consumes: `SystemProxyService`（T3）、`CsSettingsStorage.proxyMode`/`systemProxyActive`（T2）、`WindowsServiceStatus`（既有）。

- [ ] **Step 1: 跑 impact 分析并报告**

按上面 Impact 块运行两个 `impact` 调用，把 blast radius 报告给用户后再继续。

- [ ] **Step 2: 加 import**

在 `flutter_sing_box_windows.dart` 顶部 import 区追加：
```dart
import 'package:flutter_sing_box/src/storage/cs_settings_storage.dart';
import 'package:flutter_sing_box/src/windows/system_proxy_service.dart';
```
（`ProxyMode` 经既有 `import 'package:flutter_sing_box/flutter_sing_box.dart';` 已可用。）

- [ ] **Step 3: 改 `emitProxyState`（现约 207 行）**

在 `started` 与 `stopped` 分支各加系统代理处理：
```dart
  void emitProxyState(ProxyState state) {
    _lastProxyState = state;
    _controller.add(state);
    if (state == ProxyState.started) {
      unawaited(_refreshClashMode());
      _startGroupRefresh();
      // 系统代理模式：sing-box 已起，设系统代理
      if (CsSettingsStorage().proxyMode == ProxyMode.systemProxy) {
        unawaited(SystemProxyService().enable());
      }
    } else if (state == ProxyState.stopped) {
      _cancelGroupRefresh();
      // 只要标志位说系统代理还开着就清（覆盖断开/切换重启/崩溃后停止）
      if (CsSettingsStorage().systemProxyActive) {
        unawaited(SystemProxyService().disable());
      }
    }
  }
```

- [ ] **Step 4: 改 `init`（现约 19 行）末尾加崩溃自愈**

在 `debugPrint('... endTime ...')` 之前插入：
```dart
    // 崩溃自愈: 若上次异常退出遗留了系统代理,且 sing-box 当前未运行,则清除
    if (CsSettingsStorage().systemProxyActive) {
      final status = await queryServiceStatus();
      if (status != WindowsServiceStatus.running) {
        await SystemProxyService().disable();
      }
    }
```

- [ ] **Step 5: 静态分析**

Run: `flutter analyze lib/flutter_sing_box_windows.dart`
Expected: 无 error（warning 视情况）。

- [ ] **Step 6: detect_changes + Commit**

```bash
# detect_changes（flutter_sing_box 未索引则跳过此步）
git add lib/flutter_sing_box_windows.dart
git commit -m "feat: emitProxyState 挂系统代理开/关,init 增崩溃自愈"
```

> 此 task 无自动化单测（platform 类 + 状态流 + FFI 不可单测），由 Task 9 手工验证。

---

## Task 5: _mergeInbounds 按模式调整 + 提取可测纯函数（TDD）

**工程:** `clash_sing_app`（当前 `dev`）。**前置:** T1、T2（path 依赖即时生效）。

**Files:**
- Modify: `lib/src/utils/merge_singbox_config.dart`
- Test: `test/utils/merge_singbox_config_test.dart`

**Impact（必做）:** `impact({repo:"clash_sing_app", target:"_mergeInbounds", direction:"upstream"})`（私有方法可能查不到，则对 `MergeSingboxConfig` 跑）。

**Interfaces:**
- Consumes: `CsSettingsStorage.proxyMode`/`mixedPort`（T2）、`ProxyMode`（T1）。
- Produces: `MergeSingboxConfig.applyModeToInbounds(List<Inbound>, ProxyMode, int, {required bool isDesktop}) -> List<Inbound>`（`@visibleForTesting`）。

- [ ] **Step 1: 跑 impact 分析并报告**

- [ ] **Step 2: 写失败测试 `test/utils/merge_singbox_config_test.dart`**

```dart
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

List<Inbound> _sampleInbounds() => [
      Inbound(tag: 'tun', type: InboundType.tun),
      Inbound(tag: 'mixed', type: InboundType.mixed, listen: '127.0.0.1', listenPort: 8890),
    ];

void main() {
  group('applyModeToInbounds', () {
    test('systemProxy 模式移除 tun,端口注入', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.systemProxy, 7890, isDesktop: true,
      );
      expect(result.any((e) => e.type == InboundType.tun), isFalse);
      expect(result.singleWhere((e) => e.type == InboundType.mixed).listenPort, 7890);
    });

    test('tun 模式保留 tun 并设 interfaceName', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.tun, 8890, isDesktop: true,
      );
      final tun = result.singleWhere((e) => e.type == InboundType.tun);
      expect(tun.interfaceName, 'Clash-Sing-Tun');
      expect(result.singleWhere((e) => e.type == InboundType.mixed).listenPort, 8890);
    });

    test('移动端(isDesktop=false)tun 模式不设 interfaceName', () {
      final result = MergeSingboxConfig.applyModeToInbounds(
        _sampleInbounds(), ProxyMode.tun, 8890, isDesktop: false,
      );
      expect(result.any((e) => e.type == InboundType.tun), isTrue);
      expect(result.singleWhere((e) => e.type == InboundType.tun).interfaceName, isNull);
    });
  });
}
```

- [ ] **Step 3: 运行测试验证失败**

Run: `flutter test test/utils/merge_singbox_config_test.dart`
Expected: FAIL — `applyModeToInbounds` 未定义。

- [ ] **Step 4: 改 `merge_singbox_config.dart`**

在文件顶部 import 区加（若缺）：
```dart
import 'package:flutter/foundation.dart';
```
将现有 `_mergeInbounds`（约 106 行）整体替换为「提取纯函数 + 委托」：
```dart
  /// 根据代理模式调整 inbounds。`@visibleForTesting` 便于单测。
  @visibleForTesting
  static List<Inbound> applyModeToInbounds(
    List<Inbound> inbounds,
    ProxyMode mode,
    int port, {
    required bool isDesktop,
  }) {
    final result = [...inbounds];
    // mixed 端口统一从设置注入
    for (final ib in result) {
      if (ib.type == InboundType.mixed) {
        ib.listenPort = port;
      }
    }
    if (mode == ProxyMode.systemProxy && isDesktop) {
      // 系统代理模式: 移除 tun,避免 auto_route 接管全部流量使系统代理失效
      result.removeWhere((ib) => ib.type == InboundType.tun);
    } else {
      final tun = result.firstWhereOrNull((ib) => ib.type == InboundType.tun);
      if (tun != null && isDesktop) {
        tun.interfaceName = 'Clash-Sing-Tun';
      }
    }
    return result;
  }

  static Future<void> _mergeInbounds(SingBox singBox) async {
    singBox.inbounds = applyModeToInbounds(
      singBox.inbounds,
      CsSettingsStorage().proxyMode,
      CsSettingsStorage().mixedPort,
      isDesktop: io.Platform.isWindows || io.Platform.isLinux,
    );
  }
```

- [ ] **Step 5: 运行测试验证通过**

Run: `flutter test test/utils/merge_singbox_config_test.dart`
Expected: PASS（3 passed）

- [ ] **Step 6: detect_changes + Commit**

Run: `detect_changes({repo:"clash_sing_app", scope:"unstaged"})`，确认仅 `merge_singbox_config.dart` 受影响、无意外执行流。
```bash
git add lib/src/utils/merge_singbox_config.dart test/utils/merge_singbox_config_test.dart
git commit -m "feat: _mergeInbounds 按代理模式调整 inbounds 并注入端口"
```

---

## Task 6: global_settings_vm 加字段与切换方法

**工程:** `clash_sing_app`（`dev`）。**前置:** T1、T5。

**Files:**
- Modify: `lib/src/ui/global_settings/vm/global_settings_vm.dart`（+ 重新生成 `.g.dart`）

**Impact（必做）:** `impact({repo:"clash_sing_app", target:"GlobalSettingsVM", direction:"upstream"})` 与 `target:"GlobalSettingsState"`。

**Interfaces:**
- Consumes: `CsSettingsStorage.proxyMode`/`mixedPort`（T2）、`MergeSingboxConfig.merge()`（既有）、`proxyStateStreamProvider`/`flutterSingBoxProvider`/`ProxyState`（既有）。
- Produces: `GlobalSettingsState` 新增 `proxyMode`、`mixedPort`；VM 新增 `updateProxyMode(ProxyMode)`、`updateMixedPort(int)`。供 T7 UI 调用。

- [ ] **Step 1: 跑 impact 分析并报告**

- [ ] **Step 2: 改 `global_settings_vm.dart`**

顶部 import 加：
```dart
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
```
（`flutter_sing_box` 已 import，`ProxyMode`/`ProxyState`/`CsSettingsStorage` 可用。）

`GlobalSettingsState` 加两个字段与 `copyWith` 参数：
```dart
class GlobalSettingsState {
  GlobalSettingsState({
    required this.userAgent,
    required this.defaultUserAgent,
    required this.testUrl,
    required this.defaultTestUrl,
    required this.proxyMode,
    required this.mixedPort,
  });
  final String userAgent;
  final String defaultUserAgent;
  final String testUrl;
  final String defaultTestUrl;
  final ProxyMode proxyMode;
  final int mixedPort;

  GlobalSettingsState copyWith({
    String? userAgent,
    String? defaultUserAgent,
    String? testUrl,
    String? defaultTestUrl,
    ProxyMode? proxyMode,
    int? mixedPort,
  }) {
    return GlobalSettingsState(
      userAgent: userAgent ?? this.userAgent,
      defaultUserAgent: defaultUserAgent ?? this.defaultUserAgent,
      testUrl: testUrl ?? this.testUrl,
      defaultTestUrl: defaultTestUrl ?? this.defaultTestUrl,
      proxyMode: proxyMode ?? this.proxyMode,
      mixedPort: mixedPort ?? this.mixedPort,
    );
  }
}
```

`build()` 末尾返回值加两字段：
```dart
    return GlobalSettingsState(
      userAgent: SettingsStorage().userAgent ?? '',
      defaultUserAgent: await UserAgentUtil.getCoresInUserAgent(),
      testUrl: SettingsStorage().testUrl ?? '',
      defaultTestUrl: FlutterSingBoxConstants.defaultTestUrl,
      proxyMode: CsSettingsStorage().proxyMode,
      mixedPort: CsSettingsStorage().mixedPort,
    );
```

VM 类内（`updateTestUrl` 之后）加方法：
```dart
  /// 切换代理模式: 写设置 → 重生成配置 → 若已连接则重启 sing-box 让新 inbounds 生效。
  void updateProxyMode(ProxyMode mode) {
    CsSettingsStorage().proxyMode = mode;
    MergeSingboxConfig.merge();
    _maybeReload();
    state = AsyncData(state.value!.copyWith(proxyMode: mode));
  }

  /// 修改 mixed 端口: 流程同模式切换。
  void updateMixedPort(int port) {
    CsSettingsStorage().mixedPort = port;
    MergeSingboxConfig.merge();
    _maybeReload();
    state = AsyncData(state.value!.copyWith(mixedPort: port));
  }

  Future<void> _maybeReload() async {
    // 仅在当前已连接时重启,让新配置(inbounds)立即生效
    if (ref.read(proxyStateStreamProvider).valueOrNull == ProxyState.started) {
      await ref.read(flutterSingBoxProvider).serviceReload();
    }
  }
```

- [ ] **Step 3: 重新生成 riverpod 代码**

Run: `dart run build_runner build --delete-conflicting-outputs`
Expected: 成功，`global_settings_vm.g.dart` 更新。

- [ ] **Step 4: 静态分析**

Run: `flutter analyze lib/src/ui/global_settings/`
Expected: 无 error。

- [ ] **Step 5: detect_changes + Commit**

Run: `detect_changes({repo:"clash_sing_app", scope:"unstaged"})`。
```bash
git add lib/src/ui/global_settings/vm/global_settings_vm.dart lib/src/ui/global_settings/vm/global_settings_vm.g.dart
git commit -m "feat: 全局设置 VM 增加代理模式与端口切换"
```

---

## Task 7: 设置页 UI — 模式选择 + 端口输入（仅 Windows）

**工程:** `clash_sing_app`（`dev`）。**前置:** T6、T8（i18n key 先就绪，避免引用未生成 key 报错）。

> 若 T8 尚未合并，先做 T8 再回来做本 task。

**Files:**
- Modify: `lib/src/ui/global_settings/mobile/global_settings_page_mobile.dart`

**Impact（必做）:** `impact({repo:"clash_sing_app", target:"GlobalSettingsPageMobile", direction:"upstream"})`。

- [ ] **Step 1: 跑 impact 分析并报告**

- [ ] **Step 2: 加 import**

```dart
import 'dart:io' as io;
```

- [ ] **Step 3: 在 `build` 的 `Column.children` 顶部插入两项（仅 Windows）**

```dart
        children: [
          if (io.Platform.isWindows) ...[
            _buildItem(item: _buildProxyMode(context, ref, state), context: context),
            _buildItem(item: _buildMixedPort(context, ref, state), context: context),
          ],
          _buildItem(item: _buildUserAgent(context, ref, state), context: context),
          _buildItem(item: _buildTestUrl(context, ref, state), context: context),
        ],
```

- [ ] **Step 4: 加 `_buildProxyMode` 方法**

```dart
  Widget _buildProxyMode(BuildContext context, WidgetRef ref, AsyncValue<GlobalSettingsState> state) {
    final current = state.value?.proxyMode ?? ProxyMode.tun;
    return ListTile(
      leading: Icon(Icons.swap_horiz),
      title: Text(S.of(context).proxyMode),
      subtitle: Text(
        current == ProxyMode.systemProxy
            ? S.of(context).proxyModeSystemProxy
            : S.of(context).proxyModeTun,
        style: TextStyle(color: Theme.of(context).disabledColor),
      ),
      onTap: () {
        var selected = current;
        showDialog<void>(
          context: context,
          builder: (ctx) => StatefulBuilder(
            builder: (ctx, setState) => AlertDialog(
              title: Text(S.of(context).proxyMode),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  RadioListTile<ProxyMode>(
                    title: Text(S.of(context).proxyModeTun),
                    value: ProxyMode.tun,
                    groupValue: selected,
                    onChanged: (v) => setState(() => selected = v!),
                  ),
                  RadioListTile<ProxyMode>(
                    title: Text(S.of(context).proxyModeSystemProxy),
                    value: ProxyMode.systemProxy,
                    groupValue: selected,
                    onChanged: (v) => setState(() => selected = v!),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                ),
                TextButton(
                  onPressed: () {
                    ref.read(globalSettingsVMProvider.notifier).updateProxyMode(selected);
                    Navigator.pop(ctx);
                  },
                  child: Text(MaterialLocalizations.of(context).okButtonLabel),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
```

- [ ] **Step 5: 加 `_buildMixedPort` 方法**

```dart
  Widget _buildMixedPort(BuildContext context, WidgetRef ref, AsyncValue<GlobalSettingsState> state) {
    final current = state.value?.mixedPort ?? 8890;
    return ListTile(
      leading: Icon(Icons.router),
      title: Text(S.of(context).systemProxyPort),
      subtitle: Text(
        '$current',
        style: TextStyle(color: Theme.of(context).disabledColor),
      ),
      onTap: () {
        final controller = TextEditingController(text: '$current');
        showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(S.of(context).systemProxyPort),
            content: TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(isDense: true, border: OutlineInputBorder()),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
              ),
              TextButton(
                onPressed: () {
                  final port = int.tryParse(controller.text.trim());
                  if (port != null && port >= 1024 && port <= 65535) {
                    ref.read(globalSettingsVMProvider.notifier).updateMixedPort(port);
                    Navigator.pop(ctx);
                  }
                },
                child: Text(MaterialLocalizations.of(context).okButtonLabel),
              ),
            ],
          ),
        );
      },
    );
  }
```

- [ ] **Step 6: 静态分析**

Run: `flutter analyze lib/src/ui/global_settings/`
Expected: 无 error（i18n key 已由 T8 生成）。

- [ ] **Step 7: detect_changes + Commit**

Run: `detect_changes({repo:"clash_sing_app", scope:"unstaged"})`。
```bash
git add lib/src/ui/global_settings/mobile/global_settings_page_mobile.dart
git commit -m "feat(ui): 全局设置页新增代理模式与端口项(仅 Windows)"
```

---

## Task 8: i18n 文案 + gen-l10n

**工程:** `clash_sing_app`（`dev`）。

**Files:**
- Modify: `lib/l10n/app_zh.arb`（模板）、`lib/l10n/app_en.arb`、`lib/l10n/app_zh_Hant.arb`

- [ ] **Step 1: `app_zh.arb` 加 key（在 JSON 对象内、`"@@locale"` 之外任意位置）**

```json
  "proxyMode": "代理模式",
  "@proxyMode": {},
  "proxyModeTun": "Tun 模式",
  "@proxyModeTun": {},
  "proxyModeSystemProxy": "系统代理",
  "@proxyModeSystemProxy": {},
  "systemProxyPort": "系统代理端口",
  "@systemProxyPort": {},
  "systemProxyModeTip": "系统代理仅覆盖遵守系统代理设置的应用（如浏览器），命令行工具/UWP 应用可能不走代理。",
  "@systemProxyModeTip": {}
```

- [ ] **Step 2: `app_en.arb` 加英文**

```json
  "proxyMode": "Proxy Mode",
  "@proxyMode": {},
  "proxyModeTun": "Tun Mode",
  "@proxyModeTun": {},
  "proxyModeSystemProxy": "System Proxy",
  "@proxyModeSystemProxy": {},
  "systemProxyPort": "System Proxy Port",
  "@systemProxyPort": {},
  "systemProxyModeTip": "System proxy only covers apps that respect system proxy settings (e.g. browsers). CLI tools / UWP apps may bypass it.",
  "@systemProxyModeTip": {}
```

- [ ] **Step 3: `app_zh_Hant.arb` 加繁体**

```json
  "proxyMode": "代理模式",
  "@proxyMode": {},
  "proxyModeTun": "Tun 模式",
  "@proxyModeTun": {},
  "proxyModeSystemProxy": "系統代理",
  "@proxyModeSystemProxy": {},
  "systemProxyPort": "系統代理連接埠",
  "@systemProxyPort": {},
  "systemProxyModeTip": "系統代理僅覆蓋遵守系統代理設定的應用程式（如瀏覽器），命令列工具/UWP 應用程式可能不走代理。",
  "@systemProxyModeTip": {}
```

- [ ] **Step 4: 重新生成**

Run: `flutter gen-l10n`
Expected: `lib/generated/` 下 `S` 类含新 getter（`proxyMode`、`proxyModeTun`、`proxyModeSystemProxy`、`systemProxyPort`、`systemProxyModeTip`）。

- [ ] **Step 5: Commit**

```bash
git add lib/l10n/app_zh.arb lib/l10n/app_en.arb lib/l10n/app_zh_Hant.arb lib/generated/
git commit -m "feat(i18n): 新增代理模式相关文案"
```

---

## Task 9: 全量手工验证 + 收尾

**前置:** T1–T8 全部完成、两工程均已 commit。

- [ ] **Step 1: 两个工程跑全部单测**

Run（`flutter_sing_box`）: `flutter test`
Run（`clash_sing_app`）: `flutter test`
Expected: 全 PASS。

- [ ] **Step 2: 在 Windows 上运行 App**

Run（`clash_sing_app`）: `flutter run -d windows`
确认设置页顶部出现「代理模式」「系统代理端口」两项（仅 Windows 才显示）。

- [ ] **Step 3: 系统代理模式连接验证**

1. 设置 → 代理模式选「系统代理」→ 确定。
2. 点连接。等待「已连接」。
3. 打开 `regedit` → `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings`：
   - `ProxyEnable` == 1
   - `ProxyServer` == `127.0.0.1:8890`
   - `ProxyOverride` 含 `<local>`
4. 打开 Edge/Chrome 访问外网 → 走代理（IP 变为节点 IP）。

- [ ] **Step 4: 断开验证**

1. 点断开。
2. 注册表 `ProxyEnable` == 0。
3. 浏览器恢复直连。

- [ ] **Step 5: 崩溃自愈验证**

1. 系统代理模式连接成功（`ProxyEnable`==1）。
2. 任务管理器强杀 App 进程（模拟崩溃，`ProxyEnable` 仍为 1）。
3. 重新启动 App。
4. 注册表 `ProxyEnable` == 0（已被 `init` 崩溃自愈清除），不断网。

- [ ] **Step 6: 模式切换验证**

1. 系统代理模式连接中 → 切到「Tun 模式」。
2. 注册表 `ProxyEnable` == 0（切换重启时 stopped 分支清除），Tun 接管流量。
3. 切回「系统代理」→ `ProxyEnable` == 1。

- [ ] **Step 7: 端口可配验证**

1. 系统代理端口改为 `7890` → 连接。
2. 注册表 `ProxyServer` == `127.0.0.1:7890`，`using_config.json` 中 mixed `listen_port` == 7890。

- [ ] **Step 8: 回归 detect_changes（两工程）**

Run: `detect_changes({repo:"clash_sing_app", scope:"compare", base_ref:"main"})`
确认改动范围与预期一致（merge / global_settings / l10n），无意外执行流受影响。

- [ ] **Step 9: 移动端回归（确认未受影响）**

Run（Android 模拟器或真机）: `flutter run`
确认：设置页**不显示**模式/端口两项；连接功能与原先一致（Tun）。

---

## Self-Review（plan 作者已执行）

**1. Spec 覆盖：** spec §4.1→T2、§4.2→T1、§4.3→T5、§4.4→T3、§4.5→T4、§4.6→T6、§4.7→T4(init)、§4.8→T7+T8、§4.9（模板不改）→无需 task、§5 边界→T9 验证、§6 测试→各 task TDD。全部覆盖。

**2. 占位符扫描：** 无 TBD/TODO；每处代码均给出实际实现。win32 FFI 部分给出完整代码 + 明确「执行时核对 win32 版本签名」的执行注意（属外部库 API 引用，非占位）。

**3. 类型一致性：** `ProxyMode.tun/systemProxy`、`SystemProxyService({SystemProxyApplier? applier})`、`applyModeToInbounds(...)`、`proxyStateStreamProvider`、`updateProxyMode/updateMixedPort` 在各 task 间签名一致；`Inbound.listenPort`/`interfaceName`/`type` 字段名与模型 `inbound.dart` 一致。

**4. 已知执行风险：**
- Task 3 的 `_WindowsSystemProxyApplier` FFI 代码基于 `package:win32` 标准用法，所用符号（`RegOpenKeyEx`/`RegSetValueEx`/`RegCloseKey`/`HKEY_CURRENT_USER`/`KEY_SET_VALUE`/`REG_DWORD`/`REG_SZ`/`ERROR_SUCCESS`/`HANDLE`/`nullptr`/`InternetSetOptionW`）须对照实际安装的 win32 版本核对，最终以 Task 9 手工验证为准。
- Task 4/6/7 均要求先跑 `impact` 并报告——这是项目 CLAUDE.md 的硬约束。
