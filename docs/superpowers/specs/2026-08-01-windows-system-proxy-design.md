# Windows 系统代理模式 设计文档

- 日期：2026-08-01
- 状态：待审阅
- 涉及工程：`flutter_sing_box`（主）、`clash_sing_app`；`windows_helper_service` 不改动

---

## 1. 背景与目标

Windows 端目前已通过 Tun（虚拟网卡）模式实现代理。本设计新增「系统代理」作为第二种代理模式，与 Tun **二选一**。系统代理通过设置 Windows 注册表 `HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings` 的 `ProxyEnable` / `ProxyServer`，让遵守系统代理的应用（Chrome / Edge 等）经 sing-box 的 `mixed` 入站转发流量。

**核心认知**：sing-box 自身只负责提供本地代理端口（`mixed` 入站，已存在，监听 `127.0.0.1:8890`）；「设系统代理」是宿主侧写注册表的动作，与 sing-box 解耦。

### 目标
- 用户可在设置页切换「Tun / 系统代理」两种模式（**仅 Windows 显示**）。
- 系统代理模式下，连接 sing-box 时自动开启系统代理，断开时自动清除。
- `mixed` 端口可配置（默认 `8890`）。
- App 异常退出后遗留的系统代理能在下次启动时自愈清除。

### 非目标（本期不做）
- bypass / 不代理列表的用户配置（硬编码 `<local>`）。
- PAC 自动配置脚本（`AutoConfigURL`）。
- macOS / Linux 的系统代理（仅 Windows）。
- 保存并恢复用户原有的系统代理设置（初版直接置 `ProxyEnable=0/1`，见 §5 限制）。

---

## 2. 关键决策

| 决策点 | 选择 | 理由 |
|---|---|---|
| 系统代理逻辑归属 | `flutter_sing_box` 插件 Windows 层 | `emitProxyState` 是精确状态挂钩点；`CsSettingsStorage` 同在插件层，逻辑内聚 |
| 触发时机 | `emitProxyState` 的 `started`/`stopped` 分支 | sing-box 真正起停后才设/清，时机准确 |
| 模式关系 | 二选一（Tun / 系统代理） | 同一时间只用一种 |
| 模式项显示范围 | 仅 Windows | 移动端用 VPN Service，无系统代理概念 |
| 已连接时切换模式 | 自动 `merge` + `serviceReload` | 无缝生效，无需用户手动重连 |
| Windows API 调用 | 引入 pub.dev `win32` 包 | 注册表 API 现成；`InternetSetOption` 若无封装则自写少量 FFI |
| 设置存储位置 | `CsSettingsStorage`（插件层） | 与 Clash API 端口、分应用代理一致，单一来源 |

---

## 3. 架构概览

### 数据流

```
[用户在设置页切换模式或改端口]
  → GlobalSettingsVM.updateProxyMode / updateMixedPort
  → CsSettingsStorage 写入
  → MergeSingboxConfig.merge() 重写 using_config.json
       └─ _mergeInbounds: 按模式决定 inbounds（systemProxy 模式移除 tun）
                         + 把 mixed.listenPort 注入为设置值
  → 若当前已连接：FlutterSingBox.serviceReload()（helper /restart）
       └─ emitProxyState: stopped → started
            ├─ started 且 模式==systemProxy → SystemProxyService.enable()
            └─ stopped 且 systemProxyActive==true → SystemProxyService.disable()

[用户点连接 / 断开]
  → startVpn / stopVpn → emitProxyState → 同上 enable / disable

[App 启动]
  → FlutterSingBoxWindows.init() 末尾：崩溃自愈检查
```

### 核心设计原则

**enable 与 disable 用不同的判定条件**，使所有场景（正常连接/断开、模式切换重启、崩溃后停止）都自动收敛，无需 App 层显式编排：

- `enable` 条件：**当前 `proxyMode == systemProxy`**（只在系统代理模式且 sing-box 已起时设）。
- `disable` 条件：**`systemProxyActive == true`**（只要标志位说「代理还开着」就清，与当前模式无关）。

这样模式从 systemProxy 切到 tun 时：`reload` → `stopped`（标志 true → disable）→ `started`（模式已 tun → 不 enable），自动清干净。

### 组件清单

| 组件 | 工程层 | 改动 |
|---|---|---|
| `CsSettingsStorage` | 插件 | 扩展：新增 3 字段 |
| `ProxyMode` 枚举 | 插件 | 新增 |
| `SystemProxyService` | 插件 Windows | 新增（FFI 设/清系统代理） |
| `MergeSingboxConfig._mergeInbounds` | app | 扩展（按模式调整 inbounds + 注入端口） |
| `FlutterSingBoxWindows.emitProxyState` | 插件 Windows | 扩展（挂 enable/disable） |
| `FlutterSingBoxWindows.init` | 插件 Windows | 扩展（崩溃自愈） |
| `GlobalSettingsVM` + 设置页 UI | app | 扩展（模式选择 + 端口输入） |

---

## 4. 详细设计

### 4.1 `CsSettingsStorage` 新增字段
文件：`flutter_sing_box/lib/src/storage/cs_settings_storage.dart`

参照现有 `getClashApiPort` / `setClashApiPort` 的 `getInt/setInt` + `_Keys` 模式新增：

- `ProxyMode get proxyMode` — 读 `_Keys.proxyMode`（string，存枚举 name），`firstWhere` 匹配，默认 `ProxyMode.tun`。
- `set proxyMode(ProxyMode)` — 存 `mode.name`。
- `int get mixedPort` — 读 `_Keys.mixedPort`，默认 `8890`。
- `set mixedPort(int?)` — 存。
- `bool get systemProxyActive` — 读 `_Keys.systemProxyActive`，默认 `false`。
- `set systemProxyActive(bool)` — 存。

`_Keys` 新增：`proxyMode`、`mixedPort`、`systemProxyActive`。

### 4.2 `ProxyMode` 枚举（新增）
文件：`flutter_sing_box/lib/src/constants/proxy_mode.dart`
```dart
enum ProxyMode { tun, systemProxy }
```
从 barrel `lib/flutter_sing_box.dart` 导出。

### 4.3 配置生成 `_mergeInbounds` 增强
文件：`clash_sing_app/lib/src/utils/merge_singbox_config.dart`（现 :106）

```dart
static Future<void> _mergeInbounds(SingBox singBox) async {
  // 保持 async 签名以最小改动（merge() 内 await 调用无需调整）；CsSettingsStorage 读取本身同步。
  final mode = CsSettingsStorage().proxyMode;
  final port = CsSettingsStorage().mixedPort;
  final isDesktop = io.Platform.isWindows || io.Platform.isLinux;

  // mixed 端口统一从设置注入（不再依赖模板写死的 8890）
  final mixed = singBox.inbounds.firstWhereOrNull((e) => e.type == InboundType.mixed);
  if (mixed != null) {
    mixed.listenPort = port;
  }

  final tun = singBox.inbounds.firstWhereOrNull((e) => e.type == InboundType.tun);
  if (mode == ProxyMode.systemProxy) {
    // 系统代理模式：移除 tun，避免 auto_route 接管全部流量使系统代理失效
    singBox.inbounds.removeWhere((e) => e.type == InboundType.tun);
  } else if (tun != null && isDesktop) {
    // Tun 模式：保留原行为，给 tun 设网卡名
    tun.interfaceName = 'Clash-Sing-Tun';
  }
}
```

要点：
- 系统代理模式必须移除 tun（否则 tun 的 `auto_route`+`strict_route` 会接管全部流量，系统代理形同虚设）。
- 移动端 `mode` 恒为 `tun`（UI 不显示模式选择），不会进入 `systemProxy` 分支。
- 不碰 sing-box 自带的 `platform.http_proxy`（走自己的注册表路线）。

### 4.4 `SystemProxyService`（新增）
文件：`flutter_sing_box/lib/src/windows/system_proxy_service.dart`

Windows 专属；其他平台方法体为空（`if (!io.Platform.isWindows) return;` 守卫）。

```dart
class SystemProxyService {
  Future<void> enable() async {
    if (!io.Platform.isWindows) return;
    final port = CsSettingsStorage().mixedPort;
    await _writeRegistry('127.0.0.1:$port');
    _notifyChanged();
    CsSettingsStorage().systemProxyActive = true;
  }

  Future<void> disable() async {
    if (!io.Platform.isWindows) return;
    await _clearRegistry();
    _notifyChanged();
    CsSettingsStorage().systemProxyActive = false;
  }

  // HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings
  // enable:  ProxyEnable=1(DWORD), ProxyServer=<proxy>(REG_SZ),
  //          ProxyOverride="<local>"(REG_SZ)
  // disable: ProxyEnable=0(DWORD)
  // 用 win32 包的 RegOpenCurrentUser/RegSetValueEx/RegCloseKey。
  Future<void> _writeRegistry(String proxy) async { /* ... */ }
  Future<void> _clearRegistry() async { /* ... */ }

  // InternetSetOption(NULL, INTERNET_OPTION_SETTINGS_CHANGED, NULL, 0)
  // InternetSetOption(NULL, INTERNET_OPTION_REFRESH, NULL, 0)
  // win32 包若无封装，自写 FFI 调 wininet.dll。
  void _notifyChanged() { /* ... */ }
}
```

设计要点：
- `enable` / `disable` 幂等。
- 错误处理：FFI 失败仅 `debugPrint`，**不阻断连接流程**（系统代理是 best-effort）。
- `systemProxyActive` 标志在 enable 末尾置 true、disable 末尾置 false，供崩溃自愈判断。

### 4.5 挂钩点 `emitProxyState`
文件：`flutter_sing_box/lib/flutter_sing_box_windows.dart`（现 :207）

在现有 `started`/`stopped` 分支各加一行：
```dart
if (state == ProxyState.started) {
  unawaited(_refreshClashMode());
  _startGroupRefresh();
  if (CsSettingsStorage().proxyMode == ProxyMode.systemProxy) {
    unawaited(SystemProxyService().enable());   // ← 新增
  }
} else if (state == ProxyState.stopped) {
  _cancelGroupRefresh();
  if (CsSettingsStorage().systemProxyActive) {
    unawaited(SystemProxyService().disable());  // ← 新增
  }
}
```

### 4.6 模式切换 / 端口修改流程
文件：`clash_sing_app/lib/src/ui/global_settings/vm/global_settings_vm.dart`

`GlobalSettingsState` 新增 `proxyMode`、`mixedPort` 字段及 `copyWith`。VM 新增方法（参照现有 `updateTestUrl` 的「改设置 → merge」模式）：
```dart
void updateProxyMode(ProxyMode mode) {
  CsSettingsStorage().proxyMode = mode;
  MergeSingboxConfig.merge();
  _maybeReload();
  state = AsyncData(state.value!.copyWith(proxyMode: mode));
}

void updateMixedPort(int port) {
  CsSettingsStorage().mixedPort = port;
  MergeSingboxConfig.merge();
  _maybeReload();
  state = AsyncData(state.value!.copyWith(mixedPort: port));
}

Future<void> _maybeReload() async {
  // 若当前已连接，重启 sing-box 让新配置（inbounds）生效。
  // 连接状态读 sing_box_providers.dart 暴露的 proxyStateProvider（实现时确认 provider 名）。
  if (ref.read(proxyStateProvider).valueOrNull == ProxyState.started) {
    await ref.read(flutterSingBoxProvider).serviceReload();
  }
}
```
> 注：`proxyStateProvider` 的确切名称与 `valueOrNull` 的可用性在实现时对照 `sing_box_providers.dart` 确认；若该 provider 不是 `AsyncValue<ProxyState>` 形态，按实际 API 调整读取方式。

### 4.7 崩溃自愈
文件：`flutter_sing_box/lib/flutter_sing_box_windows.dart` 的 `init()` 末尾
```dart
if (CsSettingsStorage().systemProxyActive) {
  final status = await queryServiceStatus();
  if (status != WindowsServiceStatus.running) {
    // sing-box 没在跑，但标志说系统代理还开着 → 上次异常退出遗留
    await SystemProxyService().disable();
  }
}
```
说明：若 sing-box 正在运行（`status == running`）且标志 true，说明系统代理本就该开着（用户重启 App 但服务未停），不清。

### 4.8 UI 与国际化
文件：`clash_sing_app/lib/src/ui/global_settings/mobile/global_settings_page_mobile.dart`

在 `Column.children` 顶部（仅 Windows）插入两项，照现有 `_buildTestUrl`（ListTile + AlertDialog）模式：
```dart
if (io.Platform.isWindows) ...[
  _buildItem(item: _buildProxyMode(context, ref, state), context: context),
  _buildItem(item: _buildMixedPort(context, ref, state), context: context),
],
```
- `_buildProxyMode`：ListTile，`onTap` 弹含两个 `RadioListTile`（Tun / 系统代理）的对话框，确认调 `updateProxyMode`。
- `_buildMixedPort`：ListTile + 数字 `TextField`，校验 `1024–65535`，调 `updateMixedPort`。

i18n（`app_zh.arb` 模板 + `app_en.arb` / `app_zh_Hant.arb`）新增 key：
- `proxyMode`、`proxyModeTun`、`proxyModeSystemProxy`
- `systemProxyPort`
- `systemProxyModeTip`（提示：系统代理覆盖范围小于 Tun，命令行工具/UWP 应用不走系统代理）

### 4.9 模板
`singbox_config_template.json` 中 `mixed.listen_port: 8890` 保留为默认值（merge 时由设置值覆盖），**无需改模板**。

---

## 5. 边界情况与已知限制

| 场景 | 处理 |
|---|---|
| 系统代理模式下 sing-box 启动失败 | `emitProxyState` 不到 `started` → 不 enable；用户无系统代理（不会断网） |
| 断开时 disable 失败 | `debugPrint`；标志可能残留 → 下次启动自愈清 |
| 模式切换时正在连接 | `merge` + `serviceReload`：`stopped`(disable) → `started`(按新模式决定) |
| App 崩溃后重启 | `init` 崩溃自愈清遗留代理 |
| 端口被占用 | sing-box 启动失败（现有流程报错）；系统代理未设 |
| 移动端 | 模式恒 `tun`（UI 不显示），`systemProxy` 分支不触发 |
| **用户原有系统代理设置** | **初版会覆盖**（enable 改写 `ProxyServer`、disable 置 `ProxyEnable=0`）。UI 文案提示；未来可扩展为存原值恢复 |

---

## 6. 测试策略

- `_mergeInbounds` 单测：`mode=systemProxy` → inbounds 无 tun、`mixed.listenPort` 为设置值；`mode=tun` → 含 tun 且 `interfaceName` 已设。
- `CsSettingsStorage` 新字段：参照 `test/storage/settings_storage_test.dart`，用 `MemoryStorage` mock 测读写与默认值。
- `GlobalSettingsVM`：测 `updateProxyMode`/`updateMixedPort` 触发 `merge` + `_maybeReload`（mock `flutterSingBoxProvider`）。
- `SystemProxyService`：FFI 部分难单测，抽象 `_writeRegistry`/`_clearRegistry` 为可注入接口；或仅测「设置/复位 `systemProxyActive` 标志」逻辑。
- 手工验证（Windows）：
  1. 切系统代理模式 → 连接 → 注册表 `ProxyEnable=1`、`ProxyServer=127.0.0.1:8890`、浏览器走代理。
  2. 断开 → `ProxyEnable=0`。
  3. 任务管理器强杀 App → 重启 → 代理已被自愈清除。
  4. Tun ↔ 系统代理 来回切换 → 系统代理正确开/关。

---

## 7. 跨工程改动清单

**`flutter_sing_box`**
- `pubspec.yaml`：加 `win32` 依赖（纯 Dart 包，无 native，与锁定的 mmkv 2.4.0 无冲突）。
- `lib/src/constants/proxy_mode.dart`：新增 `ProxyMode` 枚举。
- `lib/src/storage/cs_settings_storage.dart`：加 `proxyMode` / `mixedPort` / `systemProxyActive`。
- `lib/src/windows/system_proxy_service.dart`：新增 `SystemProxyService`。
- `lib/flutter_sing_box_windows.dart`：`emitProxyState` 挂钩 + `init` 崩溃自愈。
- `lib/flutter_sing_box.dart`（barrel）：导出 `ProxyMode`、`SystemProxyService`。

**`clash_sing_app`**
- `lib/src/utils/merge_singbox_config.dart`：`_mergeInbounds` 增强。
- `lib/src/ui/global_settings/vm/global_settings_vm.dart`：state 加字段 + `updateProxyMode` / `updateMixedPort`（+ `.g.dart` 重新生成）。
- `lib/src/ui/global_settings/mobile/global_settings_page_mobile.dart`：两项 UI（仅 Windows）。
- `lib/l10n/app_zh.arb` / `app_en.arb` / `app_zh_Hant.arb`：文案。
- `lib/generated/`：`flutter gen-l10n` 重新生成。

**`windows_helper_service`**：无改动。

---

## 8. 风险

- **`win32` 包兼容性**：纯 Dart 包，理论与 mmkv 2.4.0 锁定无冲突；`pub get` 验证。
- **`InternetSetOption` 自写 FFI 签名**：对照 Win32 SDK 文档，确保 `INTERNET_OPTION_SETTINGS_CHANGED`(39) / `INTERNET_OPTION_REFRESH`(37) 调用正确。
- **系统代理覆盖面 < Tun**：UI 文案须明确告知（命令行工具、UWP 应用不走系统代理），避免用户误解。
- **覆盖用户原有代理设置**：初版已知限制，文档与 UI 提示。
