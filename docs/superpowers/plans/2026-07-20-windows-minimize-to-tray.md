# Windows 最小化到系统托盘 实现计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Windows 桌面端点窗口关闭按钮(X)时隐藏到系统托盘后台运行,而非退出应用;托盘图标可恢复窗口或真正退出;行为可在设置中开关(默认开启)。

**Architecture:** 复用已引入的 `window_manager`(`WindowListener.onWindowClose` + `setPreventClose`)做关闭拦截;新增 `tray_manager` 做系统托盘;封装一个 `TrayService` 单例统一管理托盘生命周期与窗口显隐;`MyApp` 改为 `ConsumerStatefulWidget` 挂载窗口监听,`onWindowClose` 现读 `SettingsStorage().minimizeToTray` 决定隐藏还是退出。

**Tech Stack:** Flutter(Dart),`window_manager ^0.5.2`(已在用)、新增 `tray_manager ^0.5.2`、`path_provider`(已是传递依赖,显式声明);Riverpod 3、MMKV(`SettingsStorage`)、ARB 国际化。

## Global Constraints

- **平台范围**:托盘与关闭拦截仅在 `Platform.isWindows || isLinux || isMacOS` 下生效;移动端所有相关调用必须被守卫跳过,不影响 Android/iOS。
- **验收聚焦 Windows**:图标用 `assets/desktop/logo.ico`(Windows 仅接受 `.ico`,不接受 PNG,不能用 asset 路径直接传 `setIcon`)。
- **存储签名**:`KeyValueStorage.getBool(String key, {bool defaultValue = false})` 带命名参数,默认值用 `defaultValue: true` 传入,**不要**用 `?? true`(`getBool` 返回非空 bool)。
- **退出必须先销毁托盘**:`quit()` 内 `await trayManager.destroy()` 之后再 `await windowManager.destroy()`,否则托盘图标残留。
- **代码注释与 commit 消息**:简体中文。
- **生成文件不可手改**:`lib/generated/`(由 `flutter gen-l10n` 生成)、`*.g.dart`。
- **默认分支**:当前工作分支为 `dev`,所有 commit 直接打在 `dev` 上,不 merge、不开 PR(符合用户偏好)。
- **导入约定**:`tray_manager` 与 Flutter Material 都导出 `MenuItem`,导入 tray_manager 的文件须 `import 'package:flutter/material.dart' hide MenuItem;`。
- **影响分析**:按项目 CLAUDE.md 要求,改动前对涉及的既有符号(如 `MyApp`、`SettingsStorage`、`SettingsPageMobile`)用 GitNexus `impact({target, direction:"upstream"})` 评估;commit 前跑 `detect_changes({repo:"clash_sing_app"})` 核验范围。

---

## File Structure

| 文件 | 动作 | 职责 |
|---|---|---|
| `lib/src/storage/settings_storage.dart` | 修改 | 新增 `minimizeToTray` getter/setter + `_Keys.minimizeToTray` |
| `lib/l10n/app_zh.arb` | 修改 | 模板,新增 5 个 i18n key |
| `lib/l10n/app_en.arb` | 修改 | 英文,新增同名 5 key |
| `lib/l10n/app_zh_Hant.arb` | 修改 | 繁体,新增同名 5 key |
| `lib/generated/app_localizations.dart` 等 | 由工具生成 | `flutter gen-l10n` 输出,勿手改 |
| `pubspec.yaml` | 修改 | 新增 `tray_manager`、`path_provider` 依赖 |
| `lib/src/desktop/tray_service.dart` | 新建 | `TrayService` 单例:托盘生命周期 + 窗口显隐 + 事件回调 |
| `lib/main.dart` | 修改 | `MyApp` 改 `ConsumerStatefulWidget` + `WindowListener`;`main()` 调 `TrayService.init()` |
| `lib/src/ui/settings/mobile/settings_page_mobile.dart` | 修改 | 新增「桌面」分组 + 开关(平台守卫) |
| `test/storage/settings_storage_test.dart` | 新建 | `minimizeToTray` 单元测试 |

职责边界:`TrayService` 只管托盘 + 窗口显隐 + 退出;关闭策略(读设置决定 hide/quit)在 `MyApp.onWindowClose`;设置读写与 UI 各自独立。三者通过 `SettingsStorage` 与 `TrayService` 的公开方法解耦。

---

## Task 1: SettingsStorage 新增 minimizeToTray 设置项

**Files:**
- Modify: `lib/src/storage/settings_storage.dart`
- Test: `test/storage/settings_storage_test.dart`(新建)

**Interfaces:**
- Produces: `SettingsStorage().minimizeToTray`(`bool` getter,默认 `true`)与 setter。

- [ ] **Step 1: 写失败测试**

新建 `test/storage/settings_storage_test.dart`:

```dart
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(SettingsStorage.mockInit); // 注入 MemoryStorage,隔离 MMKV

  group('minimizeToTray', () {
    test('未设置时默认为 true', () {
      expect(SettingsStorage().minimizeToTray, isTrue);
    });

    test('设为 false 后读取为 false', () {
      SettingsStorage().minimizeToTray = false;
      expect(SettingsStorage().minimizeToTray, isFalse);
    });

    test('从 false 再设回 true 读取为 true', () {
      SettingsStorage().minimizeToTray = false;
      SettingsStorage().minimizeToTray = true;
      expect(SettingsStorage().minimizeToTray, isTrue);
    });
  });
}
```

- [ ] **Step 2: 跑测试确认失败**

Run: `flutter test test/storage/settings_storage_test.dart`
Expected: FAIL,编译错误 `The getter 'minimizeToTray' isn't defined`(或 NoSuchMethodError)。

- [ ] **Step 3: 最小实现**

在 `lib/src/storage/settings_storage.dart` 的 `proxiesViewMode` setter 之后(类的最后一个成员后)追加:

```dart
  /// 关闭窗口时是否最小化到系统托盘(默认开启)。仅桌面端生效。
  bool get minimizeToTray =>
      storage.getBool(_Keys.minimizeToTray, defaultValue: true);
  set minimizeToTray(bool value) =>
      storage.setBool(_Keys.minimizeToTray, value);
```

在 `_Keys` 类中追加(紧跟 `proxiesViewMode` 之后):

```dart
  static const String minimizeToTray = 'minimize_to_tray';
```

- [ ] **Step 4: 跑测试确认通过**

Run: `flutter test test/storage/settings_storage_test.dart`
Expected: PASS(3 个测试全过)。

- [ ] **Step 5: 提交**

```bash
git add lib/src/storage/settings_storage.dart test/storage/settings_storage_test.dart
git commit -m "feat(settings): 新增 minimizeToTray 设置项(默认开启)"
```

---

## Task 2: 国际化新增 5 个 key

**Files:**
- Modify: `lib/l10n/app_zh.arb`
- Modify: `lib/l10n/app_en.arb`
- Modify: `lib/l10n/app_zh_Hant.arb`
- Generate: `lib/generated/*`(`flutter gen-l10n`)

**Interfaces:**
- Produces:`S.desktopSection`、`S.minimizeToTrayTitle`、`S.minimizeToTraySubtitle`、`S.trayShowWindow`、`S.trayExit`(供 Task 4、Task 6 使用)。

- [ ] **Step 1: 在 `app_zh.arb`(模板)追加 5 个 key**

在文件末尾的最后一个 `}` 之前(注意逗号)追加:

```json
  "desktopSection": "桌面",
  "minimizeToTrayTitle": "关闭时最小化到托盘",
  "minimizeToTraySubtitle": "关闭窗口时隐藏到系统托盘,后台继续运行",
  "trayShowWindow": "显示主窗口",
  "trayExit": "退出"
```

> 注意 JSON 格式:前一个 key 的 `}` 后必须有逗号,追加内容后再接文件结尾的 `}`。

- [ ] **Step 2: 在 `app_en.arb` 追加同名 key(英文)**

```json
  "desktopSection": "Desktop",
  "minimizeToTrayTitle": "Minimize to tray on close",
  "minimizeToTraySubtitle": "Hide to system tray on close; keep running in background",
  "trayShowWindow": "Show main window",
  "trayExit": "Exit"
```

- [ ] **Step 3: 在 `app_zh_Hant.arb` 追加同名 key(繁体)**

```json
  "desktopSection": "桌面",
  "minimizeToTrayTitle": "關閉時最小化到系統匣",
  "minimizeToTraySubtitle": "關閉視窗時隱藏到系統匣,背景繼續執行",
  "trayShowWindow": "顯示主視窗",
  "trayExit": "結束"
```

- [ ] **Step 4: 生成 i18n 代码**

Run: `flutter gen-l10n`
Expected: 无报错;`lib/generated/app_localizations.dart` 等文件含 `desktopSection`、`minimizeToTrayTitle`、`minimizeToTraySubtitle`、`trayShowWindow`、`trayExit` 五个 getter。

- [ ] **Step 5: 验证生成结果**

Run(PowerShell):
`dart analyze lib/generated/app_localizations.dart`
Expected: No issues。

- [ ] **Step 6: 提交**

```bash
git add lib/l10n/app_zh.arb lib/l10n/app_en.arb lib/l10n/app_zh_Hant.arb lib/generated/
git commit -m "feat(i18n): 新增托盘与桌面设置相关文案(zh/en/zh-Hant)"
```

---

## Task 3: 声明 tray_manager 与 path_provider 依赖

**Files:**
- Modify: `pubspec.yaml`、`pubspec.lock`

**Interfaces:**
- Produces:可 `import 'package:tray_manager/tray_manager.dart';` 与 `import 'package:path_provider/path_provider.dart';`。

- [ ] **Step 1: 用 pub add 添加依赖(自动选版本并写入 pubspec)**

Run:
`flutter pub add tray_manager:^0.5.2 path_provider:^2.1.0`
Expected:命令成功,`pubspec.yaml` dependencies 出现两行,`pub get` 自动执行。

> 若 `tray_manager:^0.5.2` 因 SDK 约束报错,改为不带版本 `flutter pub add tray_manager path_provider`,让 pub 选最新兼容版。仍报错则停下排查,不要继续后续 task。

- [ ] **Step 2: 验证导入可用**

Run:
`dart analyze lib/main.dart`
Expected:No issues(依赖已就位,但尚未使用也无妨)。

- [ ] **Step 3: 提交**

```bash
git add pubspec.yaml pubspec.lock
git commit -m "chore(deps): 新增 tray_manager 与 path_provider 依赖"
```

---

## Task 4: 新建 TrayService 封装托盘与窗口显隐

**Files:**
- Create: `lib/src/desktop/tray_service.dart`

**Interfaces:**
- Consumes:`S`(Task 2 生成)、`window_manager`、`tray_manager`、`path_provider`、`rootBundle`、`assets/desktop/logo.ico`。
- Produces:`TrayService.instance` 单例,方法 `Future<void> init()`、`Future<void> localize(S localizations)`、`Future<void> hideWindow()`、`Future<void> showWindow()`、`Future<void> quit()`。

> 该 task 依赖平台窗口/托盘子系统,不写自动化测试;以 Windows 实机手动验证(Task 7)为准。本 task 以「编译通过 + 静态分析无错」为完成标准。

- [ ] **Step 1: 新建 `lib/src/desktop/tray_service.dart`,写入完整实现**

```dart
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/material.dart' hide MenuItem; // hide 避免与 tray_manager 的 MenuItem 冲突
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

/// 桌面端系统托盘服务:封装托盘生命周期、窗口显隐与退出。
///
/// 仅在 Windows/macOS/Linux 桌面平台启用;移动端调用 [init] 会直接返回。
/// 单例:通过 [instance] 访问。
class TrayService with TrayListener {
  TrayService._();
  static final TrayService _instance = TrayService._();
  static TrayService get instance => _instance;
  factory TrayService() => _instance;

  static const String _iconAsset = 'assets/desktop/logo.ico';
  static const String _iconFileName = 'tray_logo.ico';
  static const String _keyShowWindow = 'show_window';
  static const String _keyExit = 'exit_app';

  bool _initialized = false;

  /// 初始化托盘(图标/tooltip/菜单)并注册事件监听。失败时降级,不抛异常。
  Future<void> init() async {
    if (_initialized) return;
    if (!Platform.isWindows && !Platform.isMacOS && !Platform.isLinux) return;

    try {
      trayManager.addListener(this);
      await trayManager.setIcon(await _prepareIconFile());
      await trayManager.setToolTip('Clash Sing'); // localize() 会用当前语言覆盖
      await trayManager.setContextMenu(_buildMenu());
      _initialized = true;
    } catch (e) {
      // 托盘初始化失败不应阻塞应用启动:降级为「点 X 直接退出」。
      _initialized = false;
      debugPrint('TrayService.init 失败,降级不启用托盘: $e');
    }
  }

  /// 用当前 locale 刷新 tooltip 与菜单文案。需在 MaterialApp 就绪后调用。
  Future<void> localize(S localizations) async {
    if (!_initialized) return;
    try {
      await trayManager.setToolTip(localizations.appTitle);
      await trayManager.setContextMenu(_buildMenu(localizations: localizations));
    } catch (e) {
      debugPrint('TrayService.localize 失败: $e');
    }
  }

  /// 构造托盘右键菜单。未提供 [localizations] 时使用英文兜底。
  Menu _buildMenu({S? localizations}) {
    return Menu(
      items: [
        MenuItem(
          key: _keyShowWindow,
          label: localizations?.trayShowWindow ?? 'Show Window',
        ),
        MenuItem.separator(),
        MenuItem(
          key: _keyExit,
          label: localizations?.trayExit ?? 'Exit',
        ),
      ],
    );
  }

  /// 将 asset 内的 `.ico` 释放到应用支持目录,返回文件系统路径。
  /// tray_manager 的 setIcon 仅接受文件系统路径,不能直接用 asset。
  Future<String> _prepareIconFile() async {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, _iconFileName));
    if (!file.existsSync()) {
      final data = await rootBundle.load(_iconAsset);
      await file.writeAsBytes(data.buffer.asUint8List());
    }
    return file.path;
  }

  /// 隐藏窗口到系统托盘(应用不退出)。
  Future<void> hideWindow() async {
    await windowManager.hide();
  }

  /// 恢复并聚焦窗口。
  Future<void> showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  /// 真正退出:先销毁托盘(避免图标残留),再销毁窗口。
  Future<void> quit() async {
    if (_initialized) {
      try {
        await trayManager.destroy();
      } catch (e) {
        debugPrint('trayManager.destroy 失败: $e');
      }
    }
    await windowManager.destroy();
  }

  // ---- TrayListener 回调 ----

  @override
  void onTrayIconMouseDown() {
    // 左键单击托盘图标 → 恢复窗口。
    showWindow();
  }

  @override
  void onTrayIconRightMouseDown() {
    // 右键按下 → 弹出菜单(部分平台不会自动弹出 setContextMenu 设置的菜单)。
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    switch (menuItem.key) {
      case _keyShowWindow:
        showWindow();
        break;
      case _keyExit:
        quit();
        break;
    }
  }
}
```

- [ ] **Step 2: 静态分析确认无错**

Run:
`dart analyze lib/src/desktop/tray_service.dart`
Expected: No issues。若 `MenuItem` 报冲突,确认顶部 `import 'package:flutter/material.dart' hide MenuItem;` 已加。

- [ ] **Step 3: 提交**

```bash
git add lib/src/desktop/tray_service.dart
git commit -m "feat(desktop): 新增 TrayService 封装系统托盘与窗口显隐"
```

---

## Task 5: MyApp 关闭拦截 + main 初始化托盘 + 菜单本地化

**Files:**
- Modify: `lib/main.dart`

**Interfaces:**
- Consumes:`TrayService`(Task 4)、`SettingsStorage.minimizeToTray`(Task 1)、`S`(Task 2)、`window_manager.WindowListener`。
- Produces:`MyApp` 升级为 stateful + 窗口监听;`main()` 启动时初始化托盘。

> 先做影响分析:`MyApp` 是应用根,改动 blast radius 大但调用方仅 `runApp`。

- [ ] **Step 1: 影响分析(按项目约定)**

Run(GitNexus):
`impact({target:"MyApp", direction:"upstream", repo:"clash_sing_app"})`
Expected:确认直接调用方只有 `runApp`(main)。记录 risk level;若非预期的 HIGH/CRITICAL,先与维护者确认再继续。

- [ ] **Step 2: 改 `main()` 在桌面初始化托盘**

将 `lib/main.dart` 的 `main()` 中 `await _initDesktopWindow();` 这一行之后,插入:

```dart
  await TrayService.instance.init();
```

并在文件顶部 import 区追加:

```dart
import 'package:clash_sing_app/src/desktop/tray_service.dart';
```

- [ ] **Step 3: 把 `MyApp` 改为 `ConsumerStatefulWidget` + `WindowListener`**

替换现有 `class MyApp extends ConsumerWidget { ... }` 整个类(含 build)为:

```dart
class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> with WindowListener {
  @override
  void initState() {
    super.initState();
    // 仅桌面平台启用窗口关闭拦截;移动端无窗口关闭事件。
    if (io.Platform.isWindows || io.Platform.isLinux || io.Platform.isMacOS) {
      windowManager.addListener(this);
      windowManager.setPreventClose(true);
    }
  }

  @override
  void dispose() {
    if (io.Platform.isWindows || io.Platform.isLinux || io.Platform.isMacOS) {
      windowManager.removeListener(this);
    }
    super.dispose();
  }

  @override
  void onWindowClose() async {
    // 每次现读设置,切换开关无需重启即生效。
    if (SettingsStorage().minimizeToTray) {
      await TrayService.instance.hideWindow();
    } else {
      await TrayService.instance.quit();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      scaffoldMessengerKey: scaffoldMessengerKey,
      onGenerateTitle: (context) => S.of(context).appTitle,
      theme: lightTheme,
      darkTheme: darkTheme,
      themeMode: ref.watch(themeProvider),
      locale: ref.watch(localeProvider),
      localizationsDelegates: S.localizationsDelegates,
      supportedLocales: S.supportedLocales,
      routerConfig: AppRouter().router,
      builder: (context, child) {
        // builder 内 context 处于 MaterialApp 之下,可拿到 localizations。
        // locale 变化时 MyApp 重建,顺带刷新托盘 tooltip/菜单文案。
        WidgetsBinding.instance.addPostFrameCallback((_) {
          TrayService.instance.localize(S.of(context));
        });
        return child!;
      },
    );
  }
}
```

并在顶部 import 区追加(若尚无):

```dart
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:window_manager/window_manager.dart';
```

> `io`(dart:io)在现有 `main.dart` 已 `import 'dart:io' as io;`,直接复用。

- [ ] **Step 4: 静态分析 + 编译**

Run:
`dart analyze lib/main.dart`
Expected: No issues。

Run(Windows,确认能编译):
`flutter build windows --debug`
Expected: 构建成功(此步耗时较长;若仅做静态校验也可改为 `flutter analyze`)。

- [ ] **Step 5: 提交**

```bash
git add lib/main.dart
git commit -m "feat(desktop): MyApp 拦截窗口关闭并集成托盘初始化"
```

---

## Task 6: 设置页新增「桌面」分组开关

**Files:**
- Modify: `lib/src/ui/settings/mobile/settings_page_mobile.dart`

**Interfaces:**
- Consumes:`SettingsStorage.minimizeToTray`(Task 1)、`S.desktopSection / minimizeToTrayTitle / minimizeToTraySubtitle`(Task 2)。桌面端经 `ResponsiveLayout` 回退会显示该 mobile UI。

- [ ] **Step 1: 影响分析**

Run(GitNexus):
`impact({target:"SettingsPageMobile", direction:"upstream", repo:"clash_sing_app"})`
Expected:确认调用方为 `SettingsPage`;记录 risk。

- [ ] **Step 2: 在设置页追加「桌面」分组**

在 `lib/src/ui/settings/mobile/settings_page_mobile.dart` 的 `build` 方法中,`ListView` 的 children 里,在「高级配置」分组(`advancedConfiguration` 那个 `_buildGroup`)**之前**插入一个新分组。先在文件顶部 import 区加:

```dart
import 'dart:io' show Platform;
```

然后在 children 列表中插入(位置:紧挨在「高级配置」分组之前):

```dart
          if (Platform.isWindows || Platform.isLinux || Platform.isMacOS)
            _buildGroup(
              context,
              header: S.of(context).desktopSection,
              children: [
                SwitchListTile(
                  title: Text(S.of(context).minimizeToTrayTitle),
                  subtitle: Text(S.of(context).minimizeToTraySubtitle),
                  value: SettingsStorage().minimizeToTray,
                  onChanged: (value) {
                    SettingsStorage().minimizeToTray = value;
                    setState(() {});
                  },
                ),
              ],
            ),
```

- [ ] **Step 3: 静态分析**

Run:
`dart analyze lib/src/ui/settings/mobile/settings_page_mobile.dart`
Expected: No issues。

- [ ] **Step 4: 提交**

```bash
git add lib/src/ui/settings/mobile/settings_page_mobile.dart
git commit -m "feat(settings): 设置页新增「关闭时最小化到托盘」开关(仅桌面)"
```

---

## Task 7: Windows 实机手动验证与收尾

**Files:** 无代码改动;验证 + 范围核验。

- [ ] **Step 1: 构建并运行 Windows 应用**

Run:
`flutter run -d windows`
Expected:应用启动,窗口显示,系统托盘出现本应用图标(`logo.ico`)。

- [ ] **Step 2: 逐项验证验收标准**

依次核对(spec §2.2):

1. 托盘出现图标,鼠标悬停 tooltip 为应用标题(Clash Sing)。
2. 点窗口 X → 窗口隐藏、托盘保留;用其他设备/网络验证代理仍通(sing-box 未中断)。
3. 左键单击托盘图标 → 窗口恢复并获得焦点。
4. 右键托盘图标 → 菜单出现「显示主窗口」「退出」两项(当前语言)。
5. 菜单「显示主窗口」→ 窗口恢复。
6. 菜单「退出」→ 应用真正退出,托盘图标**不残留**。
7. 重新打开应用 → 设置页可见「桌面」分组与开关(默认开)。
8. 关闭开关 → 点 X 真正退出(不隐藏)。
9. 开关切回开 → 点 X 再次隐藏到托盘(无需重启)。
10. 切换语言(en/zh/zh-Hant)→ 托盘菜单文案与 tooltip 随之更新。

任一项失败 → 回到对应 task 修复,不要跳过。

- [ ] **Step 3: 移动端无回归验证(快速)**

Run:
`flutter analyze`(确保全工程无错)
若有 Android 模拟器/真机:`flutter run -d <android-device>` 确认设置页**不显示**「桌面」分组、应用正常退出无异常。(可选,若无设备则仅靠静态守卫保证。)

- [ ] **Step 4: 范围核验**

Run(GitNexus):
`detect_changes({repo:"clash_sing_app", scope:"compare", base_ref:"main"})`
Expected:changed symbols 与本计划涉及的文件一致(`SettingsStorage`、`MyApp`、`SettingsPageMobile`、新增 `TrayService`),无意外波及。若有意料之外的 affected process,排查后再收尾。

- [ ] **Step 5: 收尾确认(保持 dev 分支持默认)**

确认所有 task 已 commit、工作区干净:
Run:`git status`
Expected: nothing to commit, working tree clean。

**不 merge、不开 PR**(符合用户偏好:在 dev 上完成,保持 dev)。

---

## 自检与风险备忘

- **命名偏差说明**:spec §5.1 接口写作 `dispose()`,本计划实现为 `quit()`——`dispose` 易与 Flutter `State.dispose` 混淆,改名后语义不变(销毁托盘 + 销毁窗口 + 退出)。plan 内部统一用 `quit()`。
- `MenuItem` 命名冲突:Task 4、Task 6 凡 import tray_manager 处均 `hide MenuItem`(Task 6 仅用 Material 的 Tile,不引 tray_manager,无冲突)。
- `getBool` 默认值用命名参数 `defaultValue: true`,勿用 `?? true`(Task 1 已遵守)。
- 退出顺序:`quit()` 先 `trayManager.destroy()` 再 `windowManager.destroy()`(Task 4 已遵守)。
- 图标 asset → 文件系统路径:`_prepareIconFile` 复用,已存在则跳过写入(Task 4)。
- `tray_manager` 迁移风险:封装在 `TrayService` 内,未来换库改动局限单文件。
