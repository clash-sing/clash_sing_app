# Windows 开机自启 设计文档

- 日期：2026-08-10
- 状态：待审阅
- 涉及工程：仅 `clash_sing_app`（app 层）；`flutter_sing_box` 插件、`clash_sing_service` 不改动

---

## 1. 背景与目标

Windows 桌面端目前需用户每次开机后手动打开 App。本设计新增「开机自启」能力：用户登录 Windows 后，App 进程自动启动，停留在首页（代理保持断开，仍由用户手动点连接）。

**核心认知**：开机自启是 **App 本身**的行为（自启的是 Flutter GUI 进程，非 sing-box 内核），与既有的 `minimizeToTray`（关闭时最小化到托盘）同级、同层——属于 app 层桌面行为，不涉及 `flutter_sing_box` 插件，也不涉及 `clash_sing_service` 系统服务。

### 目标
- 在设置页「桌面」分组提供「开机自启」开关（**仅 Windows 显示**）。
- 开关打开后，用户下次登录 Windows 时 App 自动启动；关闭后取消。
- 开关状态准确反映系统真实注册表项（不漂移）。

### 非目标（本期不做）
- 自动连接代理（开机即联网）：App 自启后仍停在首页，用户手动连接。
- 静默启动（启动即最小化到托盘、不弹窗）：本期 App 正常显示窗口。
- macOS / Linux 桌面自启：仅 Windows，其他平台预留接口但不实现。
- 以管理员/系统级权限安装自启（机器启动即运行）：本期仅当前用户级（HKCU），用户登录后启动。

---

## 2. 关键决策

| 决策点 | 选择 | 理由 |
|---|---|---|
| 功能归属层 | `clash_sing_app` app 层 | 自启的是 App 进程本身，非内核/服务行为，与 `minimizeToTray` 同级 |
| 自启机制 | 注册表 `HKCU\…\Run` 键 | Windows GUI 应用最标准可靠的开机自启方式；当前用户级、无需管理员；登录时触发（GUI 需桌面会话） |
| 底层实现 | `win32` 包底层 FFI（`RegOpenKeyEx`/`RegSetValueEx`/…） | 与 `flutter_sing_box` 的 `SystemProxyService` 既定实现**完全同款**，API 确切、风格一致 |
| 开关状态权威来源 | **注册表项本身**（不存 MMKV） | 注册表既是机制也是真实状态；额外存 MMKV 会与之漂移（用户用其他工具关自启后 App 开关仍显示「开」） |
| 自启后行为 | 仅启动 App，不自动连接 | 用户明确选定的最小范围（见 §1 目标） |
| 平台范围 | 仅 Windows | 用户明确要求；macOS/Linux 预留 |
| 新增依赖 | `win32: ^6.3.0` + `ffi` | 纯 Dart 包，无 native 编译风险，与插件同版本 |

### 为什么不像 `minimizeToTray` 那样存 MMKV

`minimizeToTray` 是**纯偏好**（无系统侧权威状态），必须用 MMKV 记忆。而开机自启在系统注册表里有一个**权威的可观测状态**（`Run` 键下的 `ClashSing` 值是否存在）。直接读注册表作为开关 `value`，可保证开关与系统真实状态始终一致——即使用户在 App 外用任务管理器的「启动」页或 `regedit` 手动改了自启项，下次进设置页开关也会自动校准。若另存一份 MMKV 布尔值，反而引入两份状态需同步的复杂度与漂移风险。

---

## 3. 架构概览

### 数据流

```
[用户在设置页拨动「开机自启」开关]
  → AutoStartService.enable() / disable()
       ├─ enable:  RegOpenKeyEx(HKCU,…\Run) + RegSetValueEx(REG_SZ, '"<exePath>"') + RegCloseKey
       └─ disable: RegOpenKeyEx(HKCU,…\Run) + RegDeleteValue + RegCloseKey
  → setState() 刷新

[设置页渲染开关]
  → value = AutoStartService.instance.isEnabled
       └─ RegOpenKeyEx(KEY_QUERY_VALUE) + RegQueryValueEx(查 'ClashSing' 是否存在)

[用户登录 Windows]
  → 系统读 HKCU\…\Run → 启动 clash_sing_app.exe → App 正常显示首页
```

### 组件清单

| 组件 | 工程层 | 改动 |
|---|---|---|
| `AutoStartService` | app（新增） | 新增：注册表读写删单例 |
| `settings_page_mobile.dart` | app（扩展） | 「桌面」分组追加 Windows-only `SwitchListTile` |
| `pubspec.yaml` | app（扩展） | 新增 `win32` + `ffi` 依赖 |
| `app_zh/en/zh_Hant.arb` + `generated/` | app（扩展） | 新增 2 个 i18n key，重生成 |

---

## 4. 详细设计

### 4.1 `AutoStartService`（新增）
文件：`clash_sing_app/lib/src/desktop/auto_start_service.dart`

仿 `TrayService` 单例风格；仿插件 `SystemProxyService` / `_WindowsSystemProxyApplier` 的 `win32` 底层 FFI 写法。注册表读写抽 `AutoStartApplier` 接口便于注入测试（同插件 `SystemProxyApplier` 思路）。

```dart
import 'dart:ffi';
import 'dart:io' as io;

import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:win32/win32.dart';

/// 注册表读写抽象，便于单测注入（同插件 SystemProxyApplier 思路）。
abstract class AutoStartApplier {
  bool valueExists();
  Future<void> write(String exePath);
  Future<void> remove();
}

class AutoStartService {
  AutoStartService._();
  static final AutoStartService _instance = AutoStartService._();
  static AutoStartService get instance => _instance;
  factory AutoStartService() => _instance;

  /// 当前是否已注册开机自启：直接查注册表（权威状态）。
  bool get isEnabled {
    if (!io.Platform.isWindows) return false;
    try {
      return (_applier ?? _WindowsAutoStartApplier()).valueExists();
    } catch (e) {
      debugPrint('查询开机自启状态失败: $e');
      return false;
    }
  }

  Future<void> enable() async {
    if (!io.Platform.isWindows) return;
    try {
      // 外层加双引号，防止 exe 路径含空格时被 Run 键错误解析。
      await (_applier ?? _WindowsAutoStartApplier())
          .write('"${io.Platform.resolvedExecutable}"');
    } catch (e) {
      debugPrint('启用开机自启失败: $e');
    }
  }

  Future<void> disable() async {
    if (!io.Platform.isWindows) return;
    try {
      await (_applier ?? _WindowsAutoStartApplier()).remove();
    } catch (e) {
      debugPrint('关闭开机自启失败: $e');
    }
  }

  // 仅用于单测注入。
  AutoStartApplier? _applier;
  @visibleForTesting
  void mockApplier(AutoStartApplier? applier) => _applier = applier;
}

class _WindowsAutoStartApplier implements AutoStartApplier {
  static const _runKey =
      'SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Run';
  static const _valueName = 'ClashSing';

  @override
  bool valueExists() {
    // RegOpenKeyEx(KEY_QUERY_VALUE) + RegQueryValueEx 查值是否存在。
    //（实现时对照 win32 6.3.0 RegQueryValueEx 签名：先取长度判存在性即可。）
    ...
  }

  @override
  Future<void> write(String exePath) {
    // RegOpenKeyEx(KEY_SET_VALUE) + RegSetValueEx(REG_SZ) —— 与插件
    // SystemProxyService._setString 完全同款（using(arena) + arena.pcwstr）。
    ...
  }

  @override
  Future<void> remove() {
    // RegOpenKeyEx(KEY_SET_VALUE) + RegDeleteValue(_valueName)。
    ...
  }
}
```

设计要点：
- `Run` 键在用户登录环境下始终存在，直接 `RegOpenKeyEx` 打开即可（无需 `RegCreateKeyEx`）；若返回非 `ERROR_SUCCESS`，整体 `try/catch` 兜底。
- `enable`/`disable`/`isEnabled` 均 **best-effort**：FFI 异常仅 `debugPrint`，不抛、不阻断 UI。
- `resolvedExecutable` 在 release 构建下返回 `clash_sing_app.exe`（或 windows/runner 配置的实际 exe 名）的绝对路径，无需硬编码。
- 非 Windows：`isEnabled` 恒 `false`，`enable/disable` 空操作。

### 4.2 设置页 UI
文件：`clash_sing_app/lib/src/ui/settings/mobile/settings_page_mobile.dart`

在现有「桌面」分组（:142 守卫 `isWindows || isLinux || isMacOS`）的 `minimizeToTray` 开关之后，追加一个**仅 Windows** 的 `SwitchListTile`：

```dart
// 「桌面」分组 children 内，紧接 minimizeToTray 的 SwitchListTile：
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

要点：
- 复用现有「桌面」分组（语义内聚：均为桌面专属行为）；tile 自身加 `isWindows` 守卫，macOS/Linux 进设置页时该分组仅显示 `minimizeToTray`。
- `value` 直接读注册表（`isEnabled`）；开关切换后 `setState` 重渲染，`value` 重新查注册表，UI 与系统状态一致。
- 新增 import：`import 'package:clash_sing_app/src/desktop/auto_start_service.dart';`（与该文件现有 `package:clash_sing_app/…` 绝对路径风格一致）。

### 4.3 依赖
文件：`clash_sing_app/pubspec.yaml`

`dependencies` 新增（与 `flutter_sing_box` 插件同版本）：
```yaml
  win32: ^6.3.0
  ffi: ^2.1.0   # 版本以 pub get 解析为准，与插件一致
```
均为纯 Dart 包，无 native 编译，与锁定的 `mmkv` 2.4.0 无冲突。

### 4.4 国际化
模板 `lib/l10n/app_zh.arb` + `app_en.arb` + `app_zh_Hant.arb`，仿 `minimizeToTrayTitle/Subtitle` 新增：

| key | zh（模板） | en | zh-Hant |
|---|---|---|---|
| `launchAtLoginTitle` | 开机自启 | Launch at Startup | 開機自啟 |
| `launchAtLoginSubtitle` | 登录 Windows 时自动启动本应用 | Launch this app automatically when you sign in to Windows | 登入 Windows 時自動啟動本應用 |

随后 `flutter gen-l10n` 重生成 `lib/generated/`。

> 文案说明：注册表 `HKCU\…\Run` 严格是「用户登录时」触发，但 Windows 单用户日常语境下「开机自启」是用户最熟悉的说法，故标题用「开机自启」，副标题点明「登录 Windows 时」以求准确。

---

## 5. 边界情况与已知限制

| 场景 | 处理 |
|---|---|
| 非 Windows 平台 | `isEnabled=false`、`enable/disable` 空操作；设置页 tile 不显示 |
| FFI / 注册表调用失败 | `debugPrint`；`enable/disable` 不抛；`isEnabled` 异常返回 `false`（开关显示关） |
| exe 路径含空格 | 值数据外加双引号（`'"<path>"'`），防空格被 `Run` 键错误解析 |
| 用户在 App 外改了注册表（任务管理器「启动」页/`regedit`） | 下次进设置页 `isEnabled` 读注册表反映真实状态，开关自动校准（注册表为权威来源的好处） |
| 用户卸载/移动了 App 目录 | 注册表项指向失效路径，登录时 Windows 报「找不到」一闪而过；属系统级行为，App 内不专门处理 |
| macOS / Linux | 不实现，tile 不显示 |

---

## 6. 测试策略

- `AutoStartService`：抽象 `AutoStartApplier` 接口，单测注入 mock，验证：
  - 非 Windows 平台 `isEnabled` 恒 `false`、`enable/disable` 不调用 applier。
  - Windows 平台 `enable` 调 `write('"<resolvedExecutable>"')`、`disable` 调 `remove()`、`isEnabled` 反映 applier 返回。
  - applier 抛异常时 `enable/disable/isEnabled` 不抛（best-effort）。
- FFI 层（`_WindowsAutoStartApplier`）：真实注册表操作难单测，仅靠手工验证。
- 手工验证（Windows release 构建）：
  1. 开关拨开 → `regedit` 查 `HKCU\…\Run` 多出 `ClashSing` = `"<exePath>"`。
  2. 注销重新登录（或重启）→ App 自动启动并显示首页（代理保持断开）。
  3. 开关拨关 → `ClashSing` 项消失；再次登录不再自启。
  4. 手动在任务管理器「启动」页禁用 → 回 App 设置页，开关自动显示为关。
  5. 路径含空格（如装在 `Program Files\` 下）→ 自启正常，不被截断。

---

## 7. 改动清单（仅 `clash_sing_app`）

- `pubspec.yaml`：加 `win32` + `ffi` 依赖。
- `lib/src/desktop/auto_start_service.dart`：新增（`AutoStartService` + `AutoStartApplier` + `_WindowsAutoStartApplier`）。
- `lib/src/ui/settings/mobile/settings_page_mobile.dart`：「桌面」分组追加 Windows-only `SwitchListTile` + import。
- `lib/l10n/app_zh.arb` / `app_en.arb` / `app_zh_Hant.arb`：各加 2 个 key。
- `lib/generated/`：`flutter gen-l10n` 重生成。
- `test/desktop/auto_start_service_test.dart`（可选）：`AutoStartApplier` mock 单测。

**`flutter_sing_box` 插件、`clash_sing_service`：无改动。**

---

## 8. 风险

- **`win32` 6.3.0 注册表 API 细节**：`RegQueryValueEx` / `RegDeleteValue` 在 6.3.0 的确切强类型签名，实现时对照插件 `SystemProxyService` 已验证用法与 win32 文档，必要时写一个小调试片段确认返回码语义。
- **`Run` 键写入需 App 具备当前用户权限**：HKCU 始终可写，无需 UAC，无风险。
- **「开机自启」文案 vs 实际「登录时启动」**：副标题明确「登录 Windows 时」，避免用户误解为「按下电源键、无需登录即启动」。
