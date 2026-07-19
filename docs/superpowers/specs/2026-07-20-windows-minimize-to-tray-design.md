# Windows 最小化到系统托盘 — 设计文档

- 日期:2026-07-20
- 状态:设计已与用户确认,待编写实现计划
- 范围工程:`clash_sing_app`(Windows 桌面端)
- 相关分支:`dev`

---

## 1. 背景与目标

Windows 桌面端目前点窗口关闭按钮(X)会直接退出整个应用,导致 sing-box 代理随之中断。代理类客户端(Clash for Windows / v2rayN 等)的通行做法是:点 X 时**不退出**,而是隐藏到系统托盘(屏幕右下角通知区)后台继续运行,用户可通过托盘图标恢复窗口或真正退出。

本设计为 `clash_sing_app` 的 Windows 桌面端实现「最小化到系统托盘」能力。

**目标**:点 X 隐藏到托盘、后台保活;托盘图标可恢复窗口;提供「退出」入口;行为可在设置中开关(默认开启)。

**非目标(明确排除,见 §13)**:开机自启、托盘代理模式切换、托盘图标随状态变化、记住窗口位置/大小、macOS/Linux 图标格式适配。

---

## 2. 需求

### 2.1 用户故事

- 作为 Windows 用户,我希望点窗口关闭按钮(X)时应用不退出,而是隐藏到系统托盘后台继续运行代理。
- 作为 Windows 用户,我希望单击/双击托盘图标能恢复窗口。
- 作为 Windows 用户,我希望右键托盘图标能看到菜单,从中「显示主窗口」或「退出」。
- 作为 Windows 用户,我希望在设置里关闭「关闭即最小化到托盘」,关闭后点 X 就真正退出。

### 2.2 验收标准

1. 应用运行于 Windows 时,系统托盘出现本应用图标(使用 `assets/desktop/logo.ico`),tooltip 显示应用标题。
2. 点窗口关闭按钮(X):设置开启时窗口隐藏、应用不退出、sing-box 代理不中断、托盘图标保留。
3. 单击或双击托盘图标:窗口恢复显示并获得焦点。
4. 右键托盘图标:出现菜单,含「显示主窗口」与「退出」两项。
   - 点「显示主窗口」:等效于单击托盘。
   - 点「退出」:销毁托盘 + 销毁窗口,应用真正退出,托盘图标不残留。
5. 设置页新增开关「关闭时最小化到托盘」,默认开启;切换后无需重启即时生效。
6. 开关关闭时,点 X 直接真正退出(不隐藏)。
7. 移动端(Android/iOS)不受任何影响,不初始化托盘。
8. 应用正常退出后,系统托盘不残留图标。

---

## 3. 现状分析

- `pubspec.yaml` 已引入 `window_manager: ^0.5.2`,但仅用于 [main.dart:34-46](lib/main.dart#L34-L46) 的 `_initDesktopWindow()` 设置窗口初始大小,未做关闭拦截、无 `WindowListener`。
- `assets/desktop/logo.ico` 与 `logo.png` 已存在,且已在 `pubspec.yaml` 注册为 assets —— 托盘图标资源就绪。
- `ResponsiveLayout`([responsive_layout.dart:27](lib/src/ui/widgets/responsive_layout.dart#L27))在 `desktopUI == null` 时回退到 `mobileUI`,**桌面端目前复用 mobile UI**,故在 `SettingsPageMobile` 加开关,Windows 下即可见可操作。
- 设置存储统一走 `SettingsStorage` 单例([settings_storage.dart](lib/src/storage/settings_storage.dart)),基于 `flutter_sing_box` 暴露的 `KeyValueStorage`(MmkvStorage / MemoryStorage)。
- 国际化模板为 [app_zh.arb](lib/l10n/app_zh.arb),输出类 `S`,支持 zh / en / zh-Hant。
- `MainPageDesktop` 当前为 `Placeholder()`(桌面端 UI 整体仍在开发中),本设计不依赖它。

---

## 4. 方案选择

采用 **方案 A:`tray_manager` + 现有 `window_manager`**。

- 关闭拦截:复用 `window_manager` 的 `WindowListener.onWindowClose()` + `setPreventClose(true)`(无需新增关闭拦截依赖)。
- 系统托盘:新增 `tray_manager: ^0.5.2`(与 `window_manager` 同源、API 风格一致、跨平台)。

**理由**:与现有 `window_manager` 同生态,集成成本最低;只新增 1 个依赖;API 风格一致;未来 macOS/Linux 可复用。

**已知的迁移风险**:`tray_manager` 正逐步迁移到 `nativeapi-flutter`,当前 `0.5.2`(2025-11)稳定可用,迁移周期通常较长,风险可控。若未来必须迁移,`TrayService` 的封装边界使得替换成本仅限于单一文件。

被否方案:`system_tray`(与 window_manager 非同源,集成略生硬)、自写 Win32 原生 `Shell_NotifyIcon`(工作量大、仅 Windows、违反 YAGNI)。

---

## 5. 架构设计

### 5.1 新增组件:`TrayService`

新建 `lib/src/desktop/tray_service.dart`,单例,职责单一(封装托盘生命周期 + 窗口显隐)。对外接口:

```dart
class TrayService {
  Future<void> init();        // 创建托盘:图标、tooltip、菜单;注册点击/菜单回调
  Future<void> hideWindow();  // 隐藏窗口到托盘
  Future<void> showWindow();  // 恢复并聚焦窗口
  Future<void> dispose();     // 销毁托盘 + 真正退出窗口
}
```

- 单例 + `bool _initialized` 守卫,防重复初始化。
- `init()` 内部 `try/catch`,失败则降级为「不启用托盘」,不阻塞主流程。
- 资源准备:从 `rootBundle` 加载 `assets/desktop/logo.ico`,写入应用支持目录(或临时目录)下的文件,得到文件系统路径,供 `trayManager.setIcon(path)` 使用(Windows 仅接受 `.ico`,不接受 PNG,也不能直接用 asset 路径)。
- 菜单构建:`trayManager.buildMenu(...)`,两项「显示主窗口」「退出」。
- 点击行为:`trayManager.addListener` 监听左键单击/双击 → 调用 `showWindow()`。

### 5.2 关闭拦截挂载点:`MyApp`

将 [main.dart](lib/main.dart) 的 `MyApp` 由 `ConsumerWidget` 改为 `ConsumerStatefulWidget`,并 `with WindowListener`:

- `initState()`:`windowManager.addListener(this)` + `await windowManager.setPreventClose(true)`。
- `onWindowClose()`(override):读 `SettingsStorage().minimizeToTray`,true → `windowManager.hide()`,false → `await TrayService().dispose()`。
- `dispose()`:`windowManager.removeListener(this)`。

**为什么放根 widget**:关闭拦截是应用级关注点,必须存活于整个生命周期,不能因页面切换而丢失监听。

### 5.3 初始化时机

在 `main()` 的 `_initDesktopWindow()` 之后(或其内部桌面分支末尾),当 `Platform.isWindows || isLinux || isMacOS` 时调用 `await TrayService().init()`。移动端跳过。

---

## 6. 数据流

```
用户点窗口 X
  └─ window_manager 触发 MyApp.onWindowClose()
       └─ 读 SettingsStorage().minimizeToTray(每次现读,无需重启)
            ├─ true  → windowManager.hide()                 // 窗口消失,后台/sing-box 继续
            └─ false → TrayService.dispose()
                          └─ trayManager.destroy() + windowManager.destroy()  // 真退出

托盘左键单击/双击 → TrayService.showWindow()
                       └─ windowManager.show() + focus()    // 恢复并聚焦

托盘右键 → 菜单
            ├─ [显示主窗口] → TrayService.showWindow()
            └─ [退出]       → TrayService.dispose()
```

---

## 7. 实现要点(已核实)

### 7.1 设置存储签名(已核实)

`KeyValueStorage.getBool` 签名带命名参数(见 [flutter_sing_box key_value_storage.dart:14-16](../flutter_sing_box/lib/src/storage/key_value_storage.dart#L14-L16)):

```dart
// 正确(命名参数)
bool get minimizeToTray => storage.getBool(_Keys.minimizeToTray, defaultValue: true);
set minimizeToTray(bool v) => storage.setBool(_Keys.minimizeToTray, v);

// 错误:getBool 返回非空 bool,不能用 ?? true
```

### 7.2 托盘图标路径(已核实)

- Windows 上 `trayManager.setIcon(path)` 仅接受 `.ico` 文件系统路径;PNG 不工作;asset 路径不能直接传。
- 实现:首次 `init()` 时从 `rootBundle` 读取 `assets/desktop/logo.ico` 字节,写入 `(await pathProvider.getApplicationSupportDirectory())/tray_logo.ico`,后续 `setIcon` 使用该路径。文件已存在则跳过写入。

### 7.3 退出时托盘清理

- `TrayService.dispose()` 必须 `await trayManager.destroy()` 后再 `windowManager.destroy()`,否则托盘图标残留(经典问题,直到鼠标划过才消失)。

---

## 8. 设置项与 UI

### 8.1 存储层

[settings_storage.dart](lib/src/storage/settings_storage.dart) 新增:

```dart
bool get minimizeToTray => storage.getBool(_Keys.minimizeToTray, defaultValue: true);
set minimizeToTray(bool v) => storage.setBool(_Keys.minimizeToTray, v);
```

`_Keys` 新增 `static const String minimizeToTray = 'minimize_to_tray';`。

### 8.2 UI 层

[settings_page_mobile.dart](lib/src/ui/settings/mobile/settings_page_mobile.dart) 新增一个分组「桌面」(`S.desktopSection`),内含 `SwitchListTile`:

- 标题:`S.minimizeToTrayTitle`
- 副标题:`S.minimizeToTraySubtitle`(说明"关闭窗口时隐藏到系统托盘")
- value:`SettingsStorage().minimizeToTray`
- onChanged:写入 `SettingsStorage().minimizeToTray = v` + `setState(() {})`

仅桌面端展示的考量:该开关仅在桌面有意义,可用 `Platform.isWindows || isLinux || isMacOS` 包裹整个「桌面」分组,移动端不渲染。桌面端因 `ResponsiveLayout` 回退会复用此 mobile UI,故无需另建桌面设置页。

---

## 9. 国际化

[app_zh.arb](lib/l10n/app_zh.arb)(模板)、[app_en.arb](lib/l10n/app_en.arb)、[app_zh_Hant.arb](lib/l10n/app_zh_Hant.arb) 各新增 key(中文为模板基准):

| key | zh | en | zh-Hant |
|---|---|---|---|
| `desktopSection` | 桌面 | Desktop | 桌面 |
| `minimizeToTrayTitle` | 关闭时最小化到托盘 | Minimize to tray on close | 關閉時最小化到系統匣 |
| `minimizeToTraySubtitle` | 关闭窗口时隐藏到系统托盘,后台继续运行 | Hide window to system tray on close; keep running in background | 關閉視窗時隱藏到系統匣,背景繼續執行 |
| `trayShowWindow` | 显示主窗口 | Show main window | 顯示主視窗 |
| `trayExit` | 退出 | Exit | 結束 |

托盘 tooltip 复用 `appTitle`。改完执行 `flutter gen-l10n`。

---

## 10. 平台范围

- 托盘初始化与关闭拦截仅在桌面平台生效,守卫条件与 `_initDesktopWindow` 一致:`Platform.isWindows || isLinux || isMacOS`。
- 本次实现与验收聚焦 **Windows**:图标用 `.ico`、关闭拦截、托盘菜单全部在 Windows 上验证。
- macOS / Linux 的图标格式适配(`.png` / 不同菜单语义)留作后续,不在本次范围。代码结构(`TrayService` 封装)允许后续扩展而不影响 Windows 主路径。

---

## 11. 错误处理与边界

- **托盘初始化失败**:`TrayService.init()` 内 `try/catch`,失败时 `_initialized = false` 并 `debugPrint`;后续 `onWindowClose` 读到托盘未就绪时,即便设置开启也走「直接退出」降级路径,不影响主流程。
- **退出后托盘残留**:`dispose()` 确保 `await trayManager.destroy()`(见 §7.3)。
- **重复初始化**:`_initialized` 守卫,`init()` 幂等。
- **设置变更实时生效**:`onWindowClose` 每次现读 `SettingsStorage().minimizeToTray`,无需重启或订阅。
- **移动端不受影响**:所有桌面逻辑由平台守卫包裹;移动端 `MyApp` 的 `WindowListener` 回调不会被触发(移动端无窗口关闭事件)。
- **资源缺失**:`assets/desktop/logo.ico` 缺失时,`init()` catch 后降级(无图标托盘或不启用),不崩溃。

---

## 12. 测试策略

### 12.1 单元测试

- `SettingsStorage.minimizeToTray`:`SettingsStorage.mockInit()` 注入 `MemoryStorage`,验证:
  - 未设置时默认 `true`。
  - 设为 `false` 后读取为 `false`,再设回 `true` 读取为 `true`(读写往返)。

### 12.2 手动验证清单(Windows 实机)

1. 启动应用 → 托盘出现图标,tooltip 为应用标题。
2. 点窗口 X → 窗口隐藏、托盘保留、sing-box 代理不中断(可在隐藏期间通过其他设备验证代理仍通)。
3. 单击/双击托盘图标 → 窗口恢复并聚焦。
4. 右键托盘 → 「显示主窗口」可恢复;「退出」可真正退出。
5. 退出后托盘图标不残留。
6. 设置页关闭开关 → 点 X 真正退出(不隐藏)。
7. 开关切换后无需重启即时生效(开↔关来回切)。
8. 应用异常退出再重启 → 托盘不出现「幽灵图标」堆积(正常情况下 OS 自动清理,无需特殊处理,仅观察)。

`TrayService` 因强依赖平台窗口/托盘子系统,不写自动化测试,以手动清单为准。

---

## 13. 范围外(YAGNI)

以下明确不在本次实现范围,避免过度设计:

- 开机自启(需写注册表 / `launch_at_startup`,独立功能)。
- 托盘代理模式切换(规则/全局/直连)或暂停/恢复代理。
- 托盘图标随代理状态变化(连接/断开不同图标)。
- 记住窗口位置与大小(window_manager 已提供能力,但非本次需求)。
- macOS/Linux 图标格式与菜单语义适配。
- 关闭时弹「最小化到托盘」提示气泡(toast)。

---

## 14. 风险

| 风险 | 影响 | 缓解 |
|---|---|---|
| `tray_manager` 向 `nativeapi-flutter` 迁移,未来 breaking change | 中:后续升级可能需改代码 | `TrayService` 封装隔离;当前锁 `^0.5.2`;迁移时改动仅限单文件 |
| Windows 托盘图标在低端/慢盘上写入临时文件失败 | 低:`init` catch 降级,不崩溃 | `try/catch` + 降级为「点 X 直接退出」 |
| `setPreventClose(true)` 后某些异常路径未调 `destroy` 导致窗口关不掉 | 中:应用无法退出 | `dispose()` 统一收敛退出路径;`onWindowClose` 的 false 分支与「退出」菜单都走 `dispose()` |
| 桌面端整体仍在开发中(`MainPageDesktop` 为占位),未来引入桌面专属设置页可能重复 | 低 | 「桌面」分组用平台守卫,届时迁移即可 |

---

## 15. 落点清单(供实现计划参考)

新增:
- `lib/src/desktop/tray_service.dart` — `TrayService` 单例。
- 测试:`test/.../settings_storage_test.dart`(或并入既有 storage 测试)中追加 `minimizeToTray` 用例。

修改:
- `pubspec.yaml` — 新增 `tray_manager: ^0.5.2`、`path_provider`(若未引入,用于 `getApplicationSupportDirectory`)。
- `lib/main.dart` — `MyApp` 改 `ConsumerStatefulWidget` + `WindowListener`;`main()` 调用 `TrayService().init()`。
- `lib/src/storage/settings_storage.dart` — `minimizeToTray` getter/setter + `_Keys`。
- `lib/src/ui/settings/mobile/settings_page_mobile.dart` — 「桌面」分组 + `SwitchListTile`(平台守卫)。
- `lib/l10n/app_zh.arb` / `app_en.arb` / `app_zh_Hant.arb` — 5 个新 key + `flutter gen-l10n`。

> 注意:`path_provider` 是否已在 `flutter_sing_box` 间接可用,需在实现时确认;若已是传递依赖也建议在 `pubspec.yaml` 显式声明。

---

## 16. 退出语义（2026-07-20 用户确认）

**「退出」操作（托盘菜单「退出」、或设置开关关闭后点 X）仅结束 Flutter 应用本身**——`TrayService.quit()` 销毁托盘 + 窗口,**不停止 sing-box**。

sing-box 托管在独立的 `clash_sing_service` 系统服务进程(见 workspace CLAUDE.md 的桌面端 helper 二进制传递链),与 Flutter 应用进程解耦;Flutter 应用退出后,sing-box 继续以系统服务(LocalSystem 提权)方式运行,**代理流量不中断**。

这是**有意的产品设计**(用户 2026-07-20 明确确认:「关闭 Flutter 应用,保持 sing-box 的运行状态」),非缺陷或遗漏。终审时曾被标记为 spec gap,经用户决策确认为期望语义。

> 若未来需要「退出即停止代理」,需在 `TrayService.quit()` 中调用 `windows_helper_service` 的 `/stop` HTTP 接口(跨工程集成),应另行立项,不在本设计范围。
