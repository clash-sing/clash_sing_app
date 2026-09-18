# Android TV UI 适配实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 在同一个 APK 内为 Android TV 提供 D-pad 焦点导航 UI（主框架/开关/节点选择/订阅 Web 导入/精简设置/日志）。

**Architecture:** 壳层分支——`ResponsiveLayout` 新增 `tvUI` 参数（先判 TV 再判宽度断点），各 feature 新增 `tv/` 子目录实现与 `mobile/` 平级；TV 主框架 `MainPageTv` 用 NavigationRail 复用同一个 `StatefulNavigationShell`；VM/storage/内核通信全量复用。订阅导入走 `WebImportService`（`dart:io` HttpServer，局域网手机浏览器推送）。

**Tech Stack:** Flutter + Riverpod 3（riverpod_generator）+ material_ui 1.2.0（已含 NavigationRail）+ go_router + Kotlin MethodChannel。**零新增 pub 依赖**。

**Spec:** `docs/superpowers/specs/2026-09-18-android-tv-ui-design.md`

## Global Constraints

- 代码注释与 Git commit 消息一律**简体中文**；commit 用 conventional 前缀（如 `feat(tv):` `test(tv):`）。
- UI 组件从 `package:material_ui/material_ui.dart` 导入（**不是**官方 material）。
- 内核状态 `ProxyState` 是密封类：用 switch 模式匹配（`case ProxyStarted():`），**禁止**比较枚举常量。
- 新增/修改 `@riverpod` 注解后必须执行 `dart run build_runner build`；修改 `lib/l10n/*.arb` 后 `flutter gen-l10n`（模板 `app_zh.arb`，新 key 需同步 zh / en / zh_Hant 三个 arb，`S.of(context)` 返回非空）。
- **手机端零回归**：不改动 `mobile/` 目录与 desktop 实现的现有行为（`subs_vm.dart` 允许**新增** `reload()` 方法，不动现有方法）。
- 测试目录镜像 `lib/src` 结构（如 `lib/src/tv/…` → `test/tv/…`）。
- 每个任务提交前：`flutter analyze` 无新增告警 + 相关测试通过。按仓库 GitNexus 约定，commit 前跑 `detect_changes({repo: "clash_sing_app", scope: "unstaged"})` 确认影响面。
- MethodChannel 名常量复用 `lib/src/constants/app_constants.dart` 的 `appMethodChannel`（值 `com.cs.clash_sing_app_channel`）。
- 现有 route 常量在 `lib/src/common/app_router.dart`：`home='/'`、`proxies`、`subs`、`settings`、`log`。
- 当前 `pubspec.yaml` 的 `dependency_overrides` 处于注释状态，**不要动它**。

---

### Task 1: TV 检测与可安装性基础

**Files:**
- Modify: `android/app/src/main/kotlin/com/cs/clash_sing_app/MainActivity.kt:29-43`（when 分支新增 isTv）
- Modify: `android/app/src/main/AndroidManifest.xml:1-6`（manifest 根元素加两条 uses-feature）
- Create: `lib/src/tv/tv_detect.dart`（service + provider）
- Modify: `lib/main.dart:54`（启动链接入 init）
- Test: `test/tv/tv_detect_test.dart`

**Interfaces:**
- Consumes: `appMethodChannel` 常量（app_constants.dart）；main.dart 启动链
- Produces: `TvDetectService.instance.init()` / `.isTv`（同步 bool getter）；`isTvProvider`（`ProviderListenable<bool>`，riverpod 生成）。后续所有任务经 `ref.watch(isTvProvider)` 判 TV。

- [ ] **Step 1: 写失败测试**

创建 `test/tv/tv_detect_test.dart`：

```dart
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // 拦截平台 channel：返回 [ret] 或抛 [error]
  void mockChannel(Object? ret, [Object? error]) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(appMethodChannel), (call) async {
      if (error != null) throw error;
      return ret;
    });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel(appMethodChannel), null);
  });

  test('channel 返回 true 时 isTv 为 true', () async {
    mockChannel(true);
    final service = TvDetectService.fresh();
    await service.init();
    expect(service.isTv, isTrue);
  });

  test('channel 抛 MissingPluginException（桌面/未实现）时兜底为 false', () async {
    mockChannel(null, MissingPluginException());
    final service = TvDetectService.fresh();
    await service.init();
    expect(service.isTv, isFalse);
  });
}
```

注意：`TvDetectService` 需提供 `fresh()` 构造（返回全新实例）供测试隔离；单例 `instance` 面向生产。

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/tv/tv_detect_test.dart`
Expected: FAIL（`tv_detect.dart` 不存在，编译错误）

- [ ] **Step 3: 实现 TvDetectService 与 isTvProvider**

创建 `lib/src/tv/tv_detect.dart`（完整最终版）：

```dart
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:flutter/services.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'tv_detect.g.dart';

/// TV 设备形态检测：启动时经原生 channel 查询一次，结果全程不变。
///
/// 单例模式与 TrayService 一致；[fresh] 仅供测试构造隔离实例。
class TvDetectService {
  TvDetectService._();

  /// 测试用：构造隔离实例，不影响 [instance]
  factory TvDetectService.fresh() => TvDetectService._();

  static final TvDetectService instance = TvDetectService._();

  bool _isTv = false;
  bool get isTv => _isTv;

  /// 双重检测在原生侧完成（uiMode == TELEVISION 或 hasSystemFeature(leanback)）。
  /// 非 Android 平台 channel 抛 MissingPluginException，兜底 false。
  Future<void> init() async {
    try {
      final result = await const MethodChannel(appMethodChannel).invokeMethod<bool>('isTv');
      _isTv = result ?? false;
    } catch (_) {
      _isTv = false;
    }
  }
}

@riverpod
bool isTv(Ref ref) => TvDetectService.instance.isTv;
```

（注：本工程 riverpod_annotation 4.0.7 不再生成 `<Fn>Ref` 专用类型，统一用 `Ref`——参照 `split_tunneling_vm.dart` 的既有模式。）

- [ ] **Step 4: 生成 provider 代码并跑测试**

Run: `dart run build_runner build && flutter test test/tv/tv_detect_test.dart`
Expected: 2 个测试 PASS

- [ ] **Step 5: Kotlin 侧实现 isTv**

`MainActivity.kt` 的 `when (call.method)` 增加：

```kotlin
"isTv" -> {
    // 双重检测：uiMode 为 TV，或设备声明 leanback 特性（部分盒子 uiMode 返回 NORMAL）
    val uiMode = resources.configuration.uiMode and Configuration.UI_MODE_TYPE_MASK
    val isTv = uiMode == Configuration.UI_MODE_TYPE_TELEVISION ||
        packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
    result.success(isTv)
}
```

顶部 import 增加：`import android.content.res.Configuration`。

- [ ] **Step 6: main.dart 启动链接入**

在 `lib/main.dart:54`（`await FlutterSingBox().init();` 之后）插入：

```dart
// TV 设备形态检测（详见 src/tv/tv_detect.dart）
await TvDetectService.instance.init();
```

并加 import `'package:clash_sing_app/src/tv/tv_detect.dart'`。

- [ ] **Step 7: Manifest 加 uses-feature 两条**

`AndroidManifest.xml` 在 `<uses-permission>` 区块后加入：

```xml
<!-- Android TV 支持：不强制要求 leanback（required=false 不影响手机侧载安装） -->
<uses-feature android:name="android.software.leanback" android:required="false" />
<!-- TV 无触摸屏：不声明 required 会被部分 TV 环境拒绝安装 -->
<uses-feature android:name="android.hardware.touchscreen" android:required="false" />
```

- [ ] **Step 8: 编译与静态验证**

Run: `flutter analyze && flutter build apk --debug --target-platform android-arm64`
Expected: analyze 无新增告警；APK 构建成功（验证 Kotlin 编译与 manifest 合法性）
Run: `git diff android/app/src/main/AndroidManifest.xml`
Expected: 仅新增两条 uses-feature

- [ ] **Step 9: Commit**

```bash
git add android/app/src/main/kotlin/com/cs/clash_sing_app/MainActivity.kt \
  android/app/src/main/AndroidManifest.xml \
  lib/src/tv/tv_detect.dart lib/src/tv/tv_detect.g.dart lib/main.dart test/tv/tv_detect_test.dart
git commit -m "feat(tv): 新增 TV 设备检测与可安装性基础

- MainActivity channel 新增 isTv 双重检测（uiMode + leanback feature）
- TvDetectService 单例 + isTvProvider，启动链预热
- Manifest 声明 leanback/touchscreen 均 required=false"
```

---

### Task 2: ResponsiveLayout 新增 tvUI 分支

**Files:**
- Modify: `lib/src/ui/widgets/responsive_layout.dart`（全文 33 行，加参数与分支）
- Test: `test/ui/widgets/responsive_layout_tv_test.dart`

**Interfaces:**
- Consumes: Task 1 的 `isTvProvider`
- Produces: `ResponsiveLayout({required Widget mobileUI, Widget? desktopUI, Widget? tvUI})`——`tvUI != null && isTv` 时返回 tvUI；否则回退现有宽度断点逻辑（行为不变）。所有 feature 壳任务依赖此签名。

- [ ] **Step 1: 写失败测试**

```dart
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/widgets/responsive_layout.dart';
import 'package:flutter/material.dart' show Colors;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 视口 1280x720（TV 尺度）：宽度命中 desktop 断点，验证 tvUI 仍优先
  Widget pump(WidgetTester tester, {required bool isTv}) {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    return ProviderScope(
      overrides: [
        isTvProvider.overrideWith((ref) => isTv),
      ],
      child: const ResponsiveLayout(
        mobileUI: ColoredBox(color: Colors.red, child: Text('mobile')),
        desktopUI: ColoredBox(color: Colors.blue, child: Text('desktop')),
        tvUI: ColoredBox(color: Colors.green, child: Text('tv')),
      ),
    );
  }

  testWidgets('isTv=true 时优先返回 tvUI（无视宽度断点）', (tester) async {
    await tester.pumpWidget(pump(tester, isTv: true));
    expect(find.text('tv'), findsOneWidget);
    expect(find.text('desktop'), findsNothing);
  });

  testWidgets('isTv=false 时保持原宽度断点行为（宽屏→desktop）', (tester) async {
    await tester.pumpWidget(pump(tester, isTv: false));
    expect(find.text('desktop'), findsOneWidget);
  });

  testWidgets('isTv=true 且未提供 tvUI 时回退宽度断点', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [isTvProvider.overrideWith((ref) => true)],
        child: const ResponsiveLayout(
          mobileUI: ColoredBox(color: Colors.red, child: Text('mobile')),
          desktopUI: ColoredBox(color: Colors.blue, child: Text('desktop')),
        ),
      ),
    );
    expect(find.text('desktop'), findsOneWidget);
  });
}
```

（注：测试第三个 case 未 override provider，走单例默认 false——`instance.isTv` 冷启动即 false，成立。）

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/ui/widgets/responsive_layout_tv_test.dart`
Expected: FAIL（`tvUI` 参数不存在，编译错误）

- [ ] **Step 3: 实现**

`responsive_layout.dart` 改为：

```dart
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';

/// 跨形态布局分发：tvUI（设备形态检测）优先于 mobile/desktop（宽度断点）。
///
/// TV 屏宽必然命中 desktop 断点，故必须先判 TV；未提供 tvUI 的 feature
/// 自动回退现有分支，支持按 feature 渐进交付。
class ResponsiveLayout extends ConsumerWidget {
  final Widget mobileUI;
  final Widget? desktopUI;
  final Widget? tvUI;

  const ResponsiveLayout({
    super.key,
    required this.mobileUI,
    this.desktopUI,
    this.tvUI,
  });

  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < desktopBreakpoint;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= desktopBreakpoint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(isTvProvider)) {
      final tv = tvUI;
      if (tv != null) return tv;
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < desktopBreakpoint) {
          return mobileUI;
        } else {
          return desktopUI ?? mobileUI;
        }
      },
    );
  }
}
```

（从 StatelessWidget 改 ConsumerWidget；`static isMobile/isDesktop` 保留原签名，现有调用方不受影响。）

- [ ] **Step 4: 全量回归**

Run: `flutter analyze && flutter test`
Expected: analyze 无新增告警；**现有全部测试通过**（重点：`test/ui/main_page_err_snack_bar_test.dart` 等使用 ResponsiveLayout 的用例——它们未 override isTvProvider，走 false 路径行为不变）

- [ ] **Step 5: Commit**

```bash
git add lib/src/ui/widgets/responsive_layout.dart test/ui/widgets/responsive_layout_tv_test.dart
git commit -m "feat(tv): ResponsiveLayout 新增 tvUI 分支，设备形态检测优先于宽度断点"
```

---

### Task 3: TV 焦点基础组件

**Files:**
- Create: `lib/src/ui/widgets/tv/tv_style.dart`（焦点视觉常量）
- Create: `lib/src/ui/widgets/tv/tv_card.dart`（TvCard / TvListItem / TvSettingTile）
- Test: `test/ui/widgets/tv/tv_card_test.dart`

**Interfaces:**
- Produces（后续所有 TV 页面任务消费）:
  - `TvStyle`：`static const focusScale = 1.05`、`static const focusBorderWidth = 3.0`、`static const hitExtent = 64.0`、`static const borderRadius = 12.0`
  - `TvCard({required Widget child, void Function()? onActivate, Widget? leading, EdgeInsets padding = const EdgeInsets.all(20)})`——可聚焦卡片容器：聚焦时放大 1.05x + primary 色描边 + onSurface 高亮底色；OK 键或点击触发 onActivate
  - `TvListItem({required Widget title, Widget? subtitle, Widget? trailing, void Function()? onActivate})`——行式条目（内部基于 TvCard，最小高度 64）
  - `TvSettingTile({required String title, String? subtitle, void Function()? onActivate, Widget? trailing})`——设置行（基于 TvListItem 的语义化包装）

- [ ] **Step 1: 写失败测试**

```dart
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:flutter/material.dart' show Colors, Icons;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<void> pumpCard(WidgetTester tester, {void Function()? onActivate}) async {
    await tester.pumpWidget(
      const _Boilerplate(
        child: TvCard(onActivate: null, child: Text('卡片内容')),
      ),
    );
  }
  // …
}
```

测试用例（ Boilerplate：`MaterialApp`（material_ui 的也可）+ `Scaffold` 包裹，保证 Theme 可用）：

```dart
testWidgets('TvCard 可获得焦点且聚焦后出现描边', (tester) async {
  await tester.pumpWidget(_boilerplate(
    const TvCard(child: Text('卡片内容')),
  ));
  // 初始无焦点描边
  final card = find.byType(TvCard);
  await tester.tap(card); // tap 使其获得焦点（TVCard 内部 FocusableActionDetector）
  await tester.pumpAndSettle();
  expect(focusBorderOf(tester), isNotNull); // 断言 Container.border 存在且颜色为 primary
});

testWidgets('OK 键（Enter/Select）触发 onActivate', (tester) async {
  var activated = false;
  await tester.pumpWidget(_boilerplate(
    TvCard(onActivate: () => activated = true, child: const Text('卡片内容')),
  ));
  await tester.tap(find.byType(TvCard));
  await tester.pumpAndSettle();
  await tester.sendKeyEvent(LogicalKeyboardKey.select);
  await tester.pumpAndSettle();
  expect(activated, isTrue);
});
```

（`focusBorderOf` 辅助函数：从 TvCard 的 DecoratedBox/Container 上取 Border；若实现改为自定义 painters，改断言方式但保持两个用例语义。）

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/ui/widgets/tv/tv_card_test.dart`
Expected: FAIL（文件不存在）

- [ ] **Step 3: 实现 TvStyle 与 TvCard 族**

`tv_style.dart`：

```dart
/// TV（10-foot UI）焦点视觉与尺度规范
class TvStyle {
  TvStyle._();
  /// 聚焦放大倍数
  static const double focusScale = 1.05;
  /// 聚焦描边宽度
  static const double focusBorderWidth = 3.0;
  /// 最小可命中尺寸（dp）
  static const double hitExtent = 64.0;
  /// 卡片圆角
  static const double borderRadius = 12.0;
}
```

`tv_card.dart` 核心实现（完整骨架）：

```dart
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'tv_style.dart';

/// TV 可聚焦卡片：聚焦时放大 + primary 描边 + surfaceContainerHigh 底色。
/// OK 键 / 空格 / 点击 触发 [onActivate]；遥控器方向键由框架默认方向遍历处理。
class TvCard extends StatefulWidget {
  final Widget child;
  final void Function()? onActivate;
  final EdgeInsets padding;

  const TvCard({super.key, required this.child, this.onActivate, this.padding = const EdgeInsets.all(20)});

  @override
  State<TvCard> createState() => _TvCardState();
}

class _TvCardState extends State<TvCard> {
  final FocusNode _node = FocusNode();

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return FocusableActionDetector(
      focusNode: _node,
      enabled: widget.onActivate != null,
      // 遥控器 OK 键在 Android 上映射为 Enter/Select；键盘测试用空格
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onActivate?.call(),
        ),
      },
      child: AnimatedScale(
        scale: _node.hasFocus ? TvStyle.focusScale : 1.0,
        duration: const Duration(milliseconds: 120),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: widget.padding,
          decoration: BoxDecoration(
            color: _node.hasFocus ? scheme.surfaceContainerHigh : scheme.surfaceContainer,
            borderRadius: BorderRadius.circular(TvStyle.borderRadius),
            border: _node.hasFocus
                ? Border.all(color: scheme.primary, width: TvStyle.focusBorderWidth)
                : Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4), width: 1),
          ),
          child: DefaultTextStyle(
            style: Theme.of(context).textTheme.bodyLarge!,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
```

同文件内追加 `TvListItem` 与 `TvSettingTile`：

```dart
/// TV 行式条目：最小高度 64（TvStyle.hitExtent），title/subtitle/trailing 布局
class TvListItem extends StatelessWidget {
  final Widget title;
  final Widget? subtitle;
  final Widget? trailing;
  final void Function()? onActivate;

  const TvListItem({super.key, required this.title, this.subtitle, this.trailing, this.onActivate});

  @override
  Widget build(BuildContext context) {
    return TvCard(
      onActivate: onActivate,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: TvStyle.hitExtent - 32),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  DefaultTextStyle(
                    style: Theme.of(context).textTheme.titleMedium!,
                    child: title,
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    DefaultTextStyle(
                      style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant),
                      child: subtitle!,
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}

/// TV 设置行：语义化包装（title/subtitle 为 String）
class TvSettingTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final void Function()? onActivate;

  const TvSettingTile({super.key, required this.title, this.subtitle, this.trailing, this.onActivate});

  @override
  Widget build(BuildContext context) {
    return TvListItem(
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing,
      onActivate: onActivate,
    );
  }
}
```

注：material_ui 的 ColorScheme 若无 `surfaceContainerHigh`/`surfaceContainer`，降级用 `surfaceBright`/`surface`（写实现时以编译为准，二者其一必存在）。

- [ ] **Step 4: 跑测试**

Run: `flutter test test/ui/widgets/tv/tv_card_test.dart && flutter analyze`
Expected: PASS / 无新增告警

- [ ] **Step 5: Commit**

```bash
git add lib/src/ui/widgets/tv/ test/ui/widgets/tv/
git commit -m "feat(tv): 新增 TV 焦点基础组件 TvCard/TvListItem/TvSettingTile 与视觉规范"
```

---

### Task 4: TV 主框架 MainPageTv + 桌面入口

**Files:**
- Create: `lib/src/ui/main/tv/main_page_tv.dart`
- Modify: `lib/src/ui/main/main_page.dart:25-28`（ResponsiveLayout 传 tvUI）
- Modify: `android/app/src/main/AndroidManifest.xml`（LEANBACK_LAUNCHER + banner）
- Modify: `scripts/app_icon.ps1`（新增 banner 生成函数）
- Create: `android/app/src/main/res/drawable-xhdpi/tv_banner.png`（脚本产物，二进制入库）
- Test: `test/ui/main/main_page_tv_test.dart`

**Interfaces:**
- Consumes: Task 1 `isTvProvider`（经 ResponsiveLayout）、Task 3 `TvCard` 族；现有 `StatefulNavigationShell`
- Produces: `MainPageTv({required StatefulNavigationShell navigationShell})`——左侧 rail 四入口（home/proxies/subs/settings），branch 映射 `[0,1,2,4]`（appendRules branch=3 不入口）。后续页面任务在 branch 内渲染。

- [ ] **Step 1: 写失败测试**

`test/ui/main/main_page_tv_test.dart`（复用 `main_page_err_snack_bar_test.dart` 的 fake 模式）：

```dart
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/main/main_page.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('TV 形态渲染 NavigationRail 且为四个入口', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(overrides: [
      isTvProvider.overrideWith((ref) => true),
      stateWrapperVMProvider.overrideWith(() => _FakeStateWrapperVM()),
    ]);
    addTearDown(container.dispose);

    final router = GoRouter(
      initialLocation: '/',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (context, state, shell) => MainPage(navigationShell: shell),
          branches: [
            for (final path in ['/', '/proxies', '/subs', '/append_rules', '/settings'])
              StatefulShellBranch(
                routes: [GoRoute(path: path, builder: (c, s) => const Scaffold())],
              ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: router),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    // rail 四入口（appendRules 不入口）
    expect(find.byType(NavigationRailDestination), findsNWidgets(4));
  });
}

class _FakeStateWrapperVM extends StateWrapperVM {
  @override
  StateWrapper build() => StateWrapper(state: const ProxyStopped(), profileId: 1);
}
```

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/ui/main/main_page_tv_test.dart`
Expected: FAIL（`MainPageTv` 不存在）

- [ ] **Step 3: 实现 MainPageTv**

`lib/src/ui/main/tv/main_page_tv.dart`：

```dart
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

/// TV 主框架：左侧导航 rail + 内容区，复用手机的 StatefulNavigationShell。
///
/// rail 入口与 shell branch 的映射：appendRules（branch 3）在 TV 上无入口。
class MainPageTv extends StatelessWidget {
  final StatefulNavigationShell navigationShell;
  const MainPageTv({required this.navigationShell, super.key});

  /// rail 索引 → shell branch 索引（home=0, proxies=1, subs=2, settings=4）
  static const List<int> _railToShell = [0, 1, 2, 4];

  @override
  Widget build(BuildContext context) {
    // deep link 等场景 currentIndex 可能不在映射内（如 3），rail 选中回退 0
    final railIndex = _railToShell.indexOf(navigationShell.currentIndex);
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            minWidth: 96,
            labelType: NavigationRailLabelType.all,
            useIndicator: true,
            selectedIndex: railIndex < 0 ? 0 : railIndex,
            onDestinationSelected: (index) => navigationShell.goBranch(
              _railToShell[index],
              // 重复选择当前入口时回到分支初始位置
              initialLocation: _railToShell[index] == navigationShell.currentIndex,
            ),
            destinations: [
              NavigationRailDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: Text(S.of(context).homepage),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.dns_outlined),
                selectedIcon: Icon(Icons.dns),
                label: Text(S.of(context).outbounds),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.subscriptions_outlined),
                selectedIcon: Icon(Icons.subscriptions),
                label: Text(S.of(context).subscriptions),
              ),
              NavigationRailDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings),
                label: Text(S.of(context).settings),
              ),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: navigationShell),
        ],
      ),
    );
  }
}
```

`main_page.dart` 的 `ResponsiveLayout(...)` 增加参数：

```dart
return ResponsiveLayout(
  mobileUI: MainPageMobile(navigationShell: navigationShell),
  desktopUI: MainPageDesktop(navigationShell: navigationShell),
  tvUI: MainPageTv(navigationShell: navigationShell),
);
```

（import `'tv/main_page_tv.dart'`。）

- [ ] **Step 4: Manifest 加 LEANBACK_LAUNCHER 与 banner**

`AndroidManifest.xml` 主 Activity 的 intent-filter 改为（两个 category 同 filter，手机 launcher 不受影响）：

```xml
<intent-filter>
    <action android:name="android.intent.action.MAIN"/>
    <category android:name="android.intent.category.LAUNCHER"/>
    <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>
</intent-filter>
```

`<application>` 标签加属性：`android:banner="@drawable/tv_banner"`。

- [ ] **Step 5: 生成 TV banner**

扩展 `scripts/app_icon.ps1`：文件末尾追加 banner 生成段（参数同 `$LogoSrc`）：

```powershell
# ---- Android TV banner（320x180 xhdpi，Android TV 桌面横幅）----
$tvBannerDir = 'android\app\src\main\res\drawable-xhdpi'
New-Item -ItemType Directory -Force $tvBannerDir | Out-Null
& $magick -size 320x180 xc:"#1E6B52" `
  (Resolve-Path $LogoSrc) -resize 120x120 -gravity center -composite `
  "$tvBannerDir\tv_banner.png"
Write-Host "已生成 $tvBannerDir\tv_banner.png"
```

（`$magick` 为脚本内 `Find-Tool` 探测到的 ImageMagick 可执行文件路径变量——落盘时先读脚本确认该变量的实际名称并对齐；背景色 `#1E6B52` 为品牌绿，可按实际 logo 主色调整。）

Run: `powershell -ExecutionPolicy Bypass -File scripts\app_icon.ps1`
Expected: 控制台输出已生成 banner；`android/app/src/main/res/drawable-xhdpi/tv_banner.png` 存在且尺寸 320x180（用 `magick identify` 验证）

- [ ] **Step 6: 跑测试与编译**

Run: `flutter test test/ui/main/ && flutter analyze && flutter build apk --debug --target-platform android-arm64`
Expected: 全部 PASS；APK 构建成功（验证 banner 资源与 manifest 合法）

- [ ] **Step 7: Commit**

```bash
git add lib/src/ui/main/ test/ui/main/main_page_tv_test.dart \
  android/app/src/main/AndroidManifest.xml \
  android/app/src/main/res/drawable-xhdpi/tv_banner.png scripts/app_icon.ps1
git commit -m "feat(tv): 新增 TV 主框架（NavigationRail）与 TV 桌面入口

- MainPageTv 左侧 rail 四入口，复用 StatefulNavigationShell
- Manifest 增加 LEANBACK_LAUNCHER 与 tv_banner，TV 桌面可见入口"
```

---

### Task 5: HomePageTv（开关与状态）

**Files:**
- Create: `lib/src/ui/home/tv/home_page_tv.dart`
- Modify: `lib/src/ui/home/home_page.dart:24`（壳传 tvUI）
- Test: `test/ui/home/home_page_tv_test.dart`

**Interfaces:**
- Consumes: `stateWrapperVMProvider`（`StateWrapper.state`/`.hasProfile`/`.profileId`）、`flutterSingBoxProvider`（`startVpn()`/`stopVpn()`）、`subscriptionItemVMProvider(profileId)`
- Produces: TV 首页：居中大开关卡片（直径 200 的圆形 TvCard 式按钮）+ 状态文案 + 当前订阅名/流量摘要；无订阅时显示引导卡片跳 subs。

- [ ] **Step 1: 写失败测试**

```dart
import 'package:clash_sing_app/src/ui/home/home_page.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pumpHome(WidgetTester tester, StateWrapper state) async {
    final container = ProviderContainer(overrides: [
      stateWrapperVMProvider.overrideWith(() => _FakeStateWrapperVM(state)),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: HomePage()),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
  }

  testWidgets('未启动状态显示「点击连接」大开关', (tester) async {
    await pumpHome(tester, StateWrapper(state: const ProxyStopped(), profileId: 1));
    expect(find.byKey(const ValueKey('tv-power-button')), findsOneWidget);
  });

  testWidgets('运行中状态显示「已连接」且开关可停止', (tester) async {
    await pumpHome(tester, StateWrapper(state: const ProxyStarted(), profileId: 1));
    expect(find.byKey(const ValueKey('tv-power-button')), findsOneWidget);
  });
}

class _FakeStateWrapperVM extends StateWrapperVM {
  _FakeStateWrapperVM(this.initial);
  final StateWrapper initial;
  @override
  StateWrapper build() => initial;
}
```

注意：`HomePage` 是壳（内含 ResponsiveLayout），TV 分支需 `isTvProvider.overrideWith((ref) => true)`——pumpHome 的 overrides 里补上。`subscriptionItemVMProvider` 依赖 MMKV/文件系统，TV 页对 `hasProfile==true` 的渲染要容忍其 AsyncValue.loading/error（显示占位文案而非抛错）——测试环境 MMKV 未初始化，provider 会 error，页面必须 catch 渲染占位。

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/ui/home/home_page_tv_test.dart`
Expected: FAIL（tvUI 未接入，走的 mobile 分支找不到 key）

- [ ] **Step 3: 实现 HomePageTv**

`lib/src/ui/home/tv/home_page_tv.dart` 骨架（状态文案复用现有 l10n key：`tapToConnect`/`connecting`/`disconnecting`/`connected`/`noSubscriptions`）：

```dart
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// TV 首页：居中大开关 + 状态 + 当前订阅摘要。
///
/// 与手机版差异：不请求通知权限（TV 通知价值低，前台服务不受影响），
/// VPN 授权对话框由 TV 系统 D-pad 确认。
class HomePageTv extends ConsumerWidget {
  const HomePageTv({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stateWrapper = ref.watch(stateWrapperVMProvider);
    if (!stateWrapper.hasProfile) {
      return Center(
        child: TvCard(
          onActivate: () => context.go(AppRouter.subs),
          child: Text(S.of(context).noSubscriptions),
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 状态文案
            Text(_stateText(context, stateWrapper.state),
                style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 32),
            // 大开关：直径 200，聚焦放大描边（复用 TvCard 交互语义，自绘圆形）
            _PowerButton(state: stateWrapper.state),
            const SizedBox(height: 32),
            _SubSummary(profileId: stateWrapper.profileId),
          ],
        ),
      ),
    );
  }

  String _stateText(BuildContext context, ProxyState state) => switch (state) {
        ProxyStopped() => S.of(context).tapToConnect,
        ProxyStarting() => S.of(context).connecting,
        ProxyStopping() => S.of(context).disconnecting,
        ProxyStarted() => S.of(context).connected,
      };
}
```

`_PowerButton`：`GestureDetector`+`FocusableActionDetector` 圆形容器（`key: ValueKey('tv-power-button')`），stopped→`startVpn()`、started→`stopVpn()`、过渡态禁用；运行中底色 `Colors.green`，停止态 `onSurface.withAlpha(128)`，聚焦时外圈 primary 描边（宽 `TvStyle.focusBorderWidth`）+ 放大。`_SubSummary`：`ref.watch(subscriptionItemVMProvider(profileId))` 的 `.when(data: 订阅名+用量比, loadingOrNull/error: Text('--'))`——**必须**用 `AsyncValue.when` 且 error 分支渲染占位，不得让错误冒泡。

`home_page.dart` 壳改为：

```dart
return const ResponsiveLayout(
  mobileUI: HomePageMobile(),
  desktopUI: null,
  tvUI: HomePageTv(),
);
```

（骨架 import 区补 `package:go_router/go_router.dart` 与 `app_router.dart`——`context.go` 来自前者；`subscriptionItemVMProvider` 的 import 路径为 `package:clash_sing_app/src/ui/widgets/mobile/subscription_item_vm.dart`。）

- [ ] **Step 4: 跑测试与回归**

Run: `flutter test test/ui/home/ && flutter analyze`
Expected: PASS / 无新增告警

- [ ] **Step 5: Commit**

```bash
git add lib/src/ui/home/ test/ui/home/
git commit -m "feat(tv): 新增 TV 首页大开关与订阅摘要"
```

---

### Task 6: ProxiesPageTv（组列表 + 节点网格）

**Files:**
- Create: `lib/src/ui/proxies/tv/proxies_page_tv.dart`
- Modify: `lib/src/ui/proxies/proxies_page.dart`（壳传 tvUI）
- Test: `test/ui/proxies/proxies_page_tv_test.dart`

**Interfaces:**
- Consumes: `proxiesPageViewModelProvider`（`ProxiesPageState.groups/groupItems`、`selectProxy({groupTag, outboundTag})`、`testGroup({groupTag})`）、`sortGroupItems(group.items, SettingsStorage().proxiesSortMode)`（`utils/proxies_sort.dart`）、`ProxyState` 密封类
- Produces: 左组列表（本地选中态）+ 右节点网格 TV 页；AppBar 级操作：测速（对当前组）、排序（AlertDialog 选择，自绘三项 TvListItem，文案 switch 与 mobile 版一致）。

- [ ] **Step 1: 写失败测试**

```dart
import 'package:clash_sing_app/src/ui/proxies/proxies_page.dart';
import 'package:clash_sing_app/src/ui/proxies/vm/proxies_page_vm.dart';
import 'package:clash_sing_app/src/vm/group_vm.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:flutter/material.dart' show Scaffold;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('渲染组列表与首个分组的节点', (tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final container = ProviderContainer(overrides: [
      stateWrapperVMProvider.overrideWith(() => _FakeStateWrapperVM()),
      proxiesPageViewModelProvider.overrideWith(() => _FakeProxiesVM()),
      groupVMProvider.overrideWith(() => _FakeGroupVM()),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: ProxiesPage()),
    ));
    await tester.pumpAndSettle(const Duration(milliseconds: 50));

    expect(find.byKey(const ValueKey('tv-group-item-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-proxy-card-节点A')), findsOneWidget);
  });
}
// _FakeProxiesVM 构造含一个 selector 组（tag: '-selector', selected: '节点A'）
// 与两个 item（节点A/节点B, ClientGroupItem tag/type/urlTestTime/urlTestDelay）；
// _FakeGroupVM 返回空组状态。写实现时参照真类字段直接构造。
```

（两个 Fake 类需在测试文件内完整给出：`_FakeStateWrapperVM` 同前；`_FakeProxiesVM extends ProxiesPageViewModel` 覆写 `build()` 返回手工构造的 `ProxiesPageState(singBox: null, groups: [...], groupItems: {...})`；`ClientGroup`/`ClientGroupItem` 从 `flutter_sing_box` 导入，字段名以 `proxies_page_vm.dart:47-62` 的用法为准：tag/type/selectable/selected/isExpand/items 与 urlTestTime/urlTestDelay。）

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/ui/proxies/proxies_page_tv_test.dart`
Expected: FAIL

- [ ] **Step 3: 实现 ProxiesPageTv**

结构（`proxies_page_tv.dart`）：

```dart
import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/constants/proxies_sort_mode.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/proxies/vm/proxies_page_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/utils/proxies_sort.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// TV 代理页：左侧组列表（焦点驱动选中）+ 右侧节点网格。
class ProxiesPageTv extends ConsumerStatefulWidget {
  const ProxiesPageTv({super.key});
  @override
  ConsumerState<ProxiesPageTv> createState() => _ProxiesPageTvState();
}

class _ProxiesPageTvState extends ConsumerState<ProxiesPageTv> {
  /// 当前选中组索引（纯 UI 态，不调内核 setGroupExpand）
  int _selectedGroup = 0;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(proxiesPageViewModelProvider);
    if (state.groups.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text(S.of(context).proxyManagement)),
        body: Center(child: Text(S.of(context).noSubscriptions)),
      );
    }
    final group = state.groups[math.min(_selectedGroup, state.groups.length - 1)];
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).proxyManagement),
        actions: [
          IconButton(
            iconSize: 28,
            padding: const EdgeInsets.all(12),
            icon: const Icon(Icons.speed),
            onPressed: () => ref
                .read(proxiesPageViewModelProvider.notifier)
                .testGroup(groupTag: group.tag),
          ),
          IconButton(
            iconSize: 28,
            padding: const EdgeInsets.all(12),
            icon: const Icon(Icons.sort),
            onPressed: () => _showSortDialog(context),
          ),
        ],
      ),
      body: Row(
        children: [
          SizedBox(
            width: 320,
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: state.groups.length,
              itemBuilder: (context, index) => _buildGroupEntry(context, state, index),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: _buildNodeGrid(context, group)),
        ],
      ),
    );
  }
  // _buildGroupEntry：Padding + TvListItem(key: ValueKey('tv-group-item-$index')，
  //   title: Text(group.tag)，trailing: 选中标记 Icon(Icons.check_circle)，
  //   onActivate: setState(() => _selectedGroup = index))
  // _buildNodeGrid：GridView.builder(
  //   gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 320, childAspectRatio: 3.2),
  //   itemBuilder: 每个 sortGroupItems(group.items, SettingsStorage().proxiesSortMode) 项 →
  //     TvCard(key: ValueKey('tv-proxy-card-${item.tag}'), onActivate: group.selectable ? selectProxy(...) : null,
  //       child: Row[Expanded(Text(item.tag)), 延迟徽章 urlTestTime==0?'--':'${urlTestDelay}ms'],
  //       选中项（group.selected == item.tag）叠加 primaryContainer 底色描边)
  // _showSortDialog：AlertDialog + Column[for ProxiesSortMode.values → TvListItem(
  //   title: Text(switch 文案三行，与 mobile _sortLabel 相同的 S key：
  //     def→S.of(context).sortDefault, name→sortByName, delay→sortByDelay),
  //   trailing: 当前模式打勾，onActivate: {SettingsStorage().proxiesSortMode = mode; 关闭})]
}
```

`proxies_page.dart` 壳加 `tvUI: ProxiesPageTv()`（该壳当前结构同 home——按实际文件内容以同样的三参数方式接入）。

- [ ] **Step 4: 跑测试与回归**

Run: `flutter test test/ui/proxies/ && flutter analyze`
Expected: PASS（含现有 `proxies_sort_menu_test.dart` 回归）/ 无新增告警

- [ ] **Step 5: Commit**

```bash
git add lib/src/ui/proxies/ test/ui/proxies/
git commit -m "feat(tv): 新增 TV 代理页（左组列表+右节点网格，焦点驱动选择）"
```

---

### Task 7: WebImportService（局域网 Web 导入服务）

**Files:**
- Create: `lib/src/tv/web_import_service.dart`
- Test: `test/tv/web_import_service_test.dart`

**Interfaces:**
- Consumes: 无（纯 dart:io；订阅校验/导入由调用方在回调里做）
- Produces（Task 8 消费）:
  - `WebImportService.instance`
  - `Future<Uri?> start({required void Function(Uri subscribeLink, String? name) onSubmit, Duration timeout = const Duration(minutes: 5)})`——成功返回展示用 URL（`http://<局域网IPv4>:<port>/`），失败（重试 3 次仍 bind 失败）返回 null
  - `Future<void> stop()`；`bool get isRunning`
  - 行为：GET `/` 返回表单页；POST `/import`（urlencoded，字段 `url` 必填 + `name` 可选）校验通过后先回 200 成功页、再触发 `onSubmit`（仅首个有效提交触发一次）；非法输入回 400 错误页；任何请求重置超时计时；超时/stop 关停服务。

- [ ] **Step 1: 写失败测试**

```dart
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/tv/web_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late WebImportService service;
  setUp(() async {
    service = WebImportService.forTest();
  });
  tearDown(() async {
    await service.stop();
  });

  test('start 返回可访问的导入 URL，GET 返回表单页', () async {
    final url = await service.start(onSubmit: (_, __) {});
    expect(url, isNotNull);
    final client = HttpClient();
    addTearDown(client.close);
    final resp = await client.getUrl(url!).then((r) => r.close());
    expect(resp.statusCode, 200);
    final body = await resp.transform(utf8.decoder).join();
    expect(body, contains('<form'));
  });

  test('POST 有效 url 触发 onSubmit 且回 200', () async {
    Uri? gotLink; String? gotName;
    final url = await service.start(onSubmit: (link, name) { gotLink = link; gotName = name; });
    final client = HttpClient();
    addTearDown(client.close);
    final req = await client.postUrl(url!.resolve('/import'));
    req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
    const form = 'url=https%3A%2F%2Fexample.com%2Fsub&name=%E6%B5%8B%E8%AF%95';
    req.write(form);
    final resp = await req.close();
    expect(resp.statusCode, 200);
    await resp.transform(utf8.decoder).join();
    // onSubmit 在响应完成后同步触发
    expect(gotLink.toString(), 'https://example.com/sub');
    expect(gotName, '测试');
  });

  test('POST 空 url 回 400 且不触发 onSubmit', () async {
    var called = false;
    final url = await service.start(onSubmit: (_, __) => called = true);
    final client = HttpClient();
    addTearDown(client.close);
    final req = await client.postUrl(url!.resolve('/import'));
    req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
    req.write('url=');
    final resp = await req.close();
    expect(resp.statusCode, 400);
    expect(called, isFalse);
  });

  test('stop 后 isRunning 为 false 且端口不可再访问', () async {
    final url = await service.start(onSubmit: (_, __) {});
    await service.stop();
    expect(service.isRunning, isFalse);
    final client = HttpClient();
    addTearDown(client.close);
    expect(
      () => client.getUrl(url!).then((r) => r.close()),
      throwsA(anything),
    );
  });
}
```

（`forTest` 与 Task 1 `fresh` 同理：隔离实例工厂；生产用 `instance` 单例。）

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/tv/web_import_service_test.dart`
Expected: FAIL

- [ ] **Step 3: 实现 WebImportService**

```dart
import 'dart:async';
import 'dart:io';

/// 局域网 Web 导入服务：TV 端临时起 HTTP 服务，手机浏览器打开
/// http://<TV的IP>:<端口> 粘贴订阅 URL 推送到 TV。
///
/// 仅在导入流程期间存活：随机端口、一次性提交、超时自动关停。
class WebImportService {
  WebImportService._();
  static final WebImportService instance = WebImportService._();
  factory WebImportService.forTest() => WebImportService._();

  HttpServer? _server;
  Timer? _timer;
  void Function(Uri link, String? name)? _onSubmit;

  bool get isRunning => _server != null;

  /// 启动并返回展示用 URL；bind 连续失败 3 次或取不到局域网 IP 返回 null。
  Future<Uri?> start({
    required void Function(Uri subscribeLink, String? name) onSubmit,
    Duration timeout = const Duration(minutes: 5),
  }) async {
    await stop();
    _onSubmit = onSubmit;
    HttpServer? bound;
    for (var i = 0; i < 3 && bound == null; i++) {
      try {
        bound = await HttpServer.bind(InternetAddress.anyIPv4, 0);
      } on SocketException {
        // 端口冲突等瞬时错误：换随机端口重试
      }
    }
    if (bound == null) return null;
    final ip = await _lanIp();
    if (ip == null) {
      await bound.close(force: true);
      return null;
    }
    _server = bound;
    _resetTimer(timeout);
    bound.listen((request) => _handle(request, timeout),
        onError: (_) {}, onDone: () => _server = null);
    return Uri(scheme: 'http', host: ip, port: bound.port);
  }

  /// 取本机局域网 IPv4（排除 loopback）
  Future<String?> _lanIp() async {
    final list =
        await NetworkInterface.list(type: InternetAddressType.IPv4, includeLoopback: false);
    for (final nic in list) {
      for (final addr in nic.addresses) {
        if (!addr.isLoopback) return addr.address;
      }
    }
    return null;
  }

  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    final server = _server;
    _server = null;
    _onSubmit = null;
    await server?.close(force: true);
  }

  void _resetTimer(Duration timeout) {
    _timer?.cancel();
    _timer = Timer(timeout, () => stop());
  }

  Future<void> _handle(HttpRequest request, Duration timeout) async {
    _resetTimer(timeout);
    try {
      if (request.method == 'GET' && request.uri.path == '/') {
        await _respond(request, 200, _formHtml);
      } else if (request.method == 'POST' && request.uri.path == '/import') {
        final body = await utf8.decoder.bind(request).join();
        final fields = Uri.splitQueryString(body);
        final rawUrl = fields['url']?.trim() ?? '';
        final name = fields['name']?.trim();
        final link = Uri.tryParse(rawUrl);
        final valid = link != null &&
            (link.isScheme('http') || link.isScheme('https') || link.isScheme('file'));
        if (!valid) {
          await _respond(request, 400, _resultHtml(false));
          return;
        }
        await _respond(request, 200, _resultHtml(true));
        _onSubmit?.call(link, (name == null || name.isEmpty) ? null : name);
        // 首个有效提交后由 UI 关停（此处不自动 stop，便于 UI 展示结果态）
      } else {
        await _respond(request, 404, 'Not Found');
      }
    } catch (_) {
      try {
        await _respond(request, 500, 'Error');
      } catch (_) {}
    }
  }

  Future<void> _respond(HttpRequest request, int status, String html) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.html;
    request.response.write(html);
    await request.response.close();
  }

  static const _formHtml = '''
<!DOCTYPE html><html lang="zh"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>ClashSing 订阅导入</title>
<style>body{font-family:sans-serif;max-width:480px;margin:40px auto;padding:0 16px}
input,button{width:100%;box-sizing:border-box;padding:12px;margin-top:12px;font-size:16px}
button{background:#1E6B52;color:#fff;border:0;border-radius:8px}</style></head>
<body><h3>ClashSing 订阅导入</h3>
<form method="POST" action="/import">
<label>订阅链接（必填）</label>
<input name="url" placeholder="https://..." required>
<label>名称（可选）</label>
<input name="name" placeholder="我的订阅">
<button type="submit">发送到 TV</button></form></body></html>''';

  static String _resultHtml(bool ok) => '''
<!DOCTYPE html><html lang="zh"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"></head>
<body><h3>${ok ? '已发送，请在 TV 上确认' : '链接无效：仅支持 http(s):// 或 file://'}</h3></body></html>''';
}
```

（`utf8` 来自 `dart:convert`——顶部 import 补 `import 'dart:convert';`。）

- [ ] **Step 4: 跑测试**

Run: `flutter test test/tv/web_import_service_test.dart && flutter analyze`
Expected: 4 个测试 PASS / 无新增告警

- [ ] **Step 5: Commit**

```bash
git add lib/src/tv/web_import_service.dart test/tv/web_import_service_test.dart
git commit -m "feat(tv): 新增局域网 Web 导入服务（HttpServer 随机端口+超时关停+表单页）"
```

---

### Task 8: SubsPageTv + 订阅 Web 导入 UI

**Files:**
- Create: `lib/src/ui/subs/tv/subs_page_tv.dart`
- Create: `lib/src/ui/subs/tv/web_import_page_tv.dart`（全屏导入页）
- Modify: `lib/src/ui/subs/subs_page.dart`（壳传 tvUI）
- Modify: `lib/src/ui/subs/vm/subs_vm.dart`（新增 `reload()`，不动现有方法）
- Modify: `lib/l10n/app_zh.arb` + `app_en.arb` + `app_zh_Hant.arb`（新 key，见 Step 3）
- Test: `test/ui/subs/subs_page_tv_test.dart`

**Interfaces:**
- Consumes: `subsVMProvider`（`SubsState.profileIds`、`select(id)`、`delete(id)`、`syncAll()`、新增 `reload()`）、`subscriptionItemVMProvider(profileId)`（`SubscriptionItemState.profile`/`usedRate` 等）、`stateWrapperVMProvider.profileId`（当前订阅标记）、`WebImportService.instance`、`ProfileService.parseSubscribeLink`/`importProfile`
- Produces: `SubsPageTv`（订阅卡片列表 + 操作菜单 + Web 导入入口）；`WebImportPageTv`（显示 URL、等待、成功/失败态）；`SubsVM.reload()`（重新读 ProfileStorage）。

- [ ] **Step 1: 写失败测试**

`test/ui/subs/subs_page_tv_test.dart`（fake `subsVMProvider` + `stateWrapperVMProvider`；`subscriptionItemVMProvider` 是 family——测试 override：`subscriptionItemVMProvider(1).overrideWith(...)` 或让页面容忍其 loading/error 占位）：

```dart
testWidgets('空订阅时显示 Web 导入入口卡片', (tester) async {
  // override subsVMProvider 返回 SubsState(profileIds: [])、
  // stateWrapperVMProvider 返回 profileId=0；isTvProvider override true
  await pumpSubs(tester, ids: []);
  expect(find.byKey(const ValueKey('tv-web-import-entry')), findsOneWidget);
});

testWidgets('有订阅时渲染订阅卡片且当前订阅有标记', (tester) async {
  await pumpSubs(tester, ids: [1, 2], currentProfileId: 1);
  expect(find.byKey(const ValueKey('tv-sub-card-1')), findsOneWidget);
  expect(find.byKey(const ValueKey('tv-sub-card-current-1')), findsOneWidget);
});
```

（`pumpSubs` 辅助：视口 1280x720 + `MaterialApp(home: SubsPage())`，fake `_FakeSubsVM` 构造 `SubsState(profileIds: ids)`。）

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/ui/subs/subs_page_tv_test.dart`
Expected: FAIL

- [ ] **Step 3: 新增 l10n key（三个 arb 同步）**

`app_zh.arb` 增加：

```json
"webImport": "Web 导入",
"webImportTip": "在手机浏览器打开以下地址，粘贴订阅链接发送到 TV",
"webImportWaiting": "等待手机提交…",
"webImportSuccess": "导入成功",
"webImportFailed": "导入失败",
"webImportTimeout": "等待超时，请重试",
"setAsCurrent": "设为当前订阅",
"syncSubscription": "更新订阅",
"deleteSubscription": "删除订阅"
```

`app_en.arb`：`Web Import` / `Open the address below in your phone browser and send the subscription link to the TV` / `Waiting for phone…` / `Imported` / `Import failed` / `Timed out, please retry` / `Set as current` / `Update subscription` / `Delete subscription`。
`app_zh_Hant.arb`：`Web 匯入` / `在手機瀏覽器開啟以下位址，貼上訂閱連結傳送到 TV` / `等待手機提交…` / `匯入成功` / `匯入失敗` / `等待逾時，請重試` / `設為目前訂閱` / `更新訂閱` / `刪除訂閱`。

Run: `flutter gen-l10n`
Expected: 无报错，`lib/generated/` 更新

- [ ] **Step 4: SubsVM 新增 reload()**

`subs_vm.dart`（在 `syncAll()` 前插入；`refresh()` 的 Deprecated 注释不动）：

```dart
/// 重新读取本地 profile 列表（Web 导入等外部添加后刷新 UI）
void reload() {
  state = state.copyWith(profileIds: ProfileStorage().getProfileIds());
}
```

Run: `dart run build_runner build`（如生成文件无变化可跳过——未改注解）

- [ ] **Step 5: 实现 SubsPageTv 与 WebImportPageTv**

`subs_page_tv.dart` 骨架：

```dart
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/subs/vm/subs_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item_vm.dart';
import 'package:clash_sing_app/src/common/app_router.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// TV 订阅页：卡片列表（当前订阅打勾）+ 操作菜单对话框 + Web 导入入口。
class SubsPageTv extends ConsumerWidget {
  const SubsPageTv({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(subsVMProvider);
    final currentId = ref.watch(stateWrapperVMProvider).profileId;
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).subscriptionManagement)),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: state.profileIds.length + 1, // 末尾固定 Web 导入入口
        itemBuilder: (context, index) {
          if (index == state.profileIds.length) {
            return Padding(
              padding: const EdgeInsets.only(top: 12),
              child: TvCard(
                key: const ValueKey('tv-web-import-entry'),
                onActivate: () => context.push(AppRouter.tvWebImport),
                child: Row(children: [
                  const Icon(Icons.add_circle_outline, size: 36),
                  const SizedBox(width: 16),
                  Text(S.of(context).webImport, style: Theme.of(context).textTheme.titleLarge),
                ]),
              ),
            );
          }
          final id = state.profileIds[index];
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _SubCard(
              key: ValueKey('tv-sub-card-$id'),
              profileId: id,
              isCurrent: id == currentId,
            ),
          );
        },
      ),
    );
  }
}
```

（import 用 `package:go_router/go_router.dart` 的 `context.push`。）

`_SubCard`：`subscriptionItemVMProvider(profileId)` 的 AsyncValue——data 态显示 `profile.name` + 用量行（`usedData/totalData` 为 null 时省略），当前订阅叠加 primary 描边与 `key: ValueKey('tv-sub-card-current-$id')` 的 `Icons.check_circle`；onActivate 打开操作菜单 `showDialog`（AlertDialog + Column 三个 `TvListItem`：设为当前（`subsVM.select(id)`）/ 更新（`subscriptionItemVM.syncSubscription()`）/ 删除（`subsVM.delete(id)`），选择后 `Navigator.pop`）。loading/error 态渲染占位卡片（`Text('--')`）。

`web_import_page_tv.dart`（`StatefulWidget`，状态机 idle→waiting→success/failed/timeout）：

```dart
// initState：WebImportService.instance.start(onSubmit: _onSubmitted)
// _onSubmitted(Uri link, String? name) async：
//   1. parseSubscribeLink 已由 service 校验过 scheme；直接：
//      await ProfileService().importProfile(
//        subscribeLink: link, name: name,
//        userAgent: SettingsStorage().userAgent ?? await UserAgentUtil.getDefaultUserAgent());
//   2. 成功：setState(success) + ref.read(subsVMProvider.notifier).reload()
//      + 4 秒后（Timer）Navigator.pop 回列表页
//   3. 异常：setState(failed)（SnackBarUtil.showError 详情）
// dispose：WebImportService.instance.stop() + Timer 取消
// waiting 态 UI：大号 Uri 文本（SelectableText，手机可能需要看全）+ webImportWaiting 文案
// timeout 处理：service.stop 后 isRunning=false 无法直接通知 UI——
//   start() 前记录 DeadlineTimer（与 service 同 5 分钟），到点 setState(timeout)
```

路由：`app_router.dart` 常量区增加 `static const String tvWebImport = '/tv-web-import';`（与 `log` 常量并列），顶层 routes 增加：

```dart
GoRoute(
  path: tvWebImport,
  builder: (BuildContext context, GoRouterState state) {
    return const WebImportPageTv();
  },
),
```

（import `subs/tv/web_import_page_tv.dart`；该路由手机端不可达——无入口，无需防护。）

- [ ] **Step 6: 跑测试与回归**

Run: `flutter test test/ui/subs/ && flutter analyze && flutter test`
Expected: 全部 PASS / 无新增告警

- [ ] **Step 7: Commit**

```bash
git add lib/src/ui/subs/ lib/l10n/ lib/generated/ lib/src/common/app_router.dart test/ui/subs/
git commit -m "feat(tv): 新增 TV 订阅页与局域网 Web 导入全流程

- 订阅卡片列表 + 设为当前/更新/删除操作菜单
- WebImportPageTv 全屏导入页，成功后自动返回并刷新列表"
```

---

### Task 9: SettingsPageTv（精简设置）

**Files:**
- Create: `lib/src/ui/settings/tv/settings_page_tv.dart`
- Modify: `lib/src/ui/settings/settings_page.dart`（壳传 tvUI）
- Test: `test/ui/settings/settings_page_tv_test.dart`

**Interfaces:**
- Consumes: `themeProvider`/`themeProvider.notifier.setThemeMode()`、`localeProvider`/`.setLocale()`、`SettingsStorage`（`allowInsecureConnections`/`logLevel`）、`DioClient().allowBadCertificates`、`FlutterSingBox().getSingBoxVersion()`、`PubspecReader`
- Produces: `SettingsPageTv`——分组：外观（主题）/ 语言 / 高级（允许不安全连接）/ 日志（级别 + 查看日志入口 `context.push(AppRouter.log)`）/ 版本（sing-box 版本 + App 版本）。**不含** splitTunneling / globalSettings / appendRules 入口。

- [ ] **Step 1: 写失败测试**

```dart
testWidgets('渲染精简设置项且不含分应用代理/全局设置入口', (tester) async {
  // pump：视口 1280x720、isTvProvider=true、MaterialApp(home: SettingsPage())
  // （themeProvider/localeProvider 用真 provider——其 notifier 只写 MMKV，
  //   测试环境 MMKV 未初始化会炸：改用 overrideWith 假 notifier，或页面
  //   仅 build 阶段 watch 不写——ThemeMode 切换 dialog 未打开则不触发写。
  //   保险起见 override themeProvider 与 localeProvider。）
  expect(find.byKey(const ValueKey('tv-setting-theme')), findsOneWidget);
  expect(find.byKey(const ValueKey('tv-setting-log')), findsOneWidget);
  expect(find.text(S 的 splitTunneling 文案), findsNothing);
  expect(find.text(S 的 globalSettings 文案), findsNothing);
});
```

（splitTunneling/globalSettings 文案 key：`S.of(context).splitTunneling` / `.globalSettings`——断言 TV 页不含这两个入口。）

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/ui/settings/settings_page_tv_test.dart`
Expected: FAIL

- [ ] **Step 3: 实现 SettingsPageTv**

结构（复用 Task 3 `TvSettingTile`；分组标题用 `TextTheme.titleMedium` + primary 色，同 mobile `_buildGroup` 视觉）：

```dart
/// TV 精简设置页：主题/语言/允许不安全连接/日志级别+入口/版本信息。
/// 分应用代理、全局设置、追加规则不进 TV 入口（见设计文档）。
class SettingsPageTv extends ConsumerStatefulWidget {
  const SettingsPageTv({super.key});
  @override
  ConsumerState<SettingsPageTv> createState() => _SettingsPageTvState();
}

class _SettingsPageTvState extends ConsumerState<SettingsPageTv> {
  String singBoxVersion = 'unknown';

  @override
  void initState() {
    super.initState();
    Future(() async {
      singBoxVersion = await FlutterSingBox().getSingBoxVersion();
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final locale = ref.watch(localeProvider);
    return Scaffold(
      appBar: AppBar(title: Text(S.of(context).settings)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _group(context, S.of(context).theme, [
            TvSettingTile(
              key: const ValueKey('tv-setting-theme'),
              title: S.of(context).appTheme,
              subtitle: _themeLabel(context, themeMode),
              trailing: const Icon(Icons.chevron_right),
              onActivate: () => _pickTheme(context),
            ),
          ]),
          // 语言组：同上 key 'tv-setting-locale'，_pickLocale
          // 高级组：Switch 受控于 SettingsStorage().allowInsecureConnections，
          //   onActivate 切换并同步 DioClient().allowBadCertificates（同 mobile 逻辑）
          // 日志组：TvSettingTile key 'tv-setting-log'，subtitle 当前级别名
          //   （SettingsStorage().logLevel?.name ?? S.of(context).defaultValue），
          //   onActivate: AlertDialog + Column[for LogLevel.values → TvListItem]，
          //   选择后 SettingsStorage().logLevel = v; 若 hasProfile 走
          //   stateWrapperVMProvider.notifier.onSelectSubscription(profileId)（同 mobile）
          // 版本组：两个不可操作 TvSettingTile（singBoxVersion / PubspecReader().version）
        ],
      ),
    );
  }
}
```

（`_pickTheme`/`_pickLocale`：`showDialog` + Column of `TvListItem`，选项遍历 `ThemeMode.values` / `[null, ...S.supportedLocales]`，文案函数照抄 mobile 版 `_getThemeString`/`_getLocaleString` 逻辑。日志级别写入后触发重载那三行参照 `settings_page_mobile.dart:246-254`。）

`settings_page.dart` 壳加 `tvUI: SettingsPageTv()`。

- [ ] **Step 4: 跑测试与回归**

Run: `flutter test test/ui/settings/ && flutter analyze`
Expected: PASS / 无新增告警

- [ ] **Step 5: Commit**

```bash
git add lib/src/ui/settings/ test/ui/settings/
git commit -m "feat(tv): 新增 TV 精简设置页（主题/语言/不安全连接/日志/版本）"
```

---

### Task 10: LogPageTv

**Files:**
- Create: `lib/src/ui/log/tv/log_page_tv.dart`
- Modify: `lib/src/ui/log/log_page.dart`（壳传 tvUI）
- Test: `test/ui/log/log_page_tv_test.dart`

**Interfaces:**
- Consumes: `logVMProvider`（`LogState.logs/isListening/levelFilters`、notifier `beginListening/pauseListening/clearLogs/onFilterChanged`）、`stateWrapperVMProvider`（是否运行）、`AppColors` 主题扩展、`LogLevel`
- Produces: `LogPageTv`——顶部操作行（清空 / 播放暂停 / 过滤，`IconButton(iconSize: 28, padding: EdgeInsets.all(12))`）+ 全屏日志列表（自动滚底，焦点不进列表）。

- [ ] **Step 1: 写失败测试**

```dart
testWidgets('运行中渲染日志列表与清空/过滤按钮', (tester) async {
  // override stateWrapperVMProvider(ProxyStarted) + logVMProvider 假 VM
  //（LogState 含两条不同级别的日志 + levelFilters 空 map）+ isTvProvider=true
  // 视口 1280x720，MaterialApp(home: LogPage())
  expect(find.byKey(const ValueKey('tv-log-clear')), findsOneWidget);
  expect(find.byKey(const ValueKey('tv-log-filter')), findsOneWidget);
  expect(find.textContaining('日志内容'), findsWidgets);
});
```

（假 `LogVM`：`extends LogVM` 覆写 `build()` 返回构造的 `LogState`——字段名以 `log_vm.dart` 实际为准，写实现前先读该文件。）

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/ui/log/log_page_tv_test.dart`
Expected: FAIL

- [ ] **Step 3: 实现 LogPageTv**

```dart
/// TV 日志页：操作行 + 全屏滚动列表（新日志自动滚底）。
/// 过滤用 AlertDialog（showMenu 在 D-pad 下焦点体验不稳）。
class LogPageTv extends ConsumerStatefulWidget {
  const LogPageTv({super.key});
  @override
  ConsumerState<LogPageTv> createState() => _LogPageTvState();
}

class _LogPageTvState extends ConsumerState<LogPageTv> {
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final logState = ref.watch(logVMProvider);
    final running = ref.watch(stateWrapperVMProvider).state == ProxyState.started;
    // 新日志到达且未暂停 → 滚到底
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || running) {
        if (_controller.hasClients) {
          _controller.jumpTo(_controller.position.maxScrollExtent);
        }
      }
    });
    return Scaffold(
      appBar: AppBar(
        title: Text(S.of(context).logs),
        actions: [
          IconButton(
            key: const ValueKey('tv-log-clear'),
            iconSize: 28, padding: const EdgeInsets.all(12),
            icon: const Icon(Icons.clear_all),
            onPressed: logState.logs.isEmpty ? null : () => ref.read(logVMProvider.notifier).clearLogs(),
          ),
          IconButton(
            key: const ValueKey('tv-log-toggle'),
            iconSize: 28, padding: const EdgeInsets.all(12),
            icon: Icon(!logState.isListening ? Icons.play_arrow : Icons.pause),
            onPressed: running
                ? () => logState.isListening
                    ? ref.read(logVMProvider.notifier).pauseListening()
                    : ref.read(logVMProvider.notifier).beginListening()
                : null,
          ),
          IconButton(
            key: const ValueKey('tv-log-filter'),
            iconSize: 28, padding: const EdgeInsets.all(12),
            icon: const Icon(Icons.filter_list),
            onPressed: () => _showFilterDialog(context, logState),
          ),
        ],
      ),
      body: IndexedStack(
        index: running ? 1 : 0,
        children: [
          Center(child: Text(S.of(context).serviceNotRunning)),
          ListView.builder(
            controller: _controller,
            padding: const EdgeInsets.all(16),
            itemCount: logState.logs.length,
            itemBuilder: (context, index) {
              // 单条渲染照抄 log_page_mobile.dart:131-148 的 Text.rich 结构
              // （级别色 AppColors + 正文），字号用 bodyLarge
              return _buildLogLine(context, logState.logs[index]);
            },
          ),
        ],
      ),
    );
  }

  void _showFilterDialog(BuildContext context, LogState logState) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(S.of(context).logs),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final level in LogLevel.values)
                CheckboxListTile(
                  value: logState.levelFilters[level],
                  title: Text(level.name),
                  onChanged: (v) => ref.read(logVMProvider.notifier).onFilterChanged(level, v!),
                ),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text(S.of(context).ok))],
      ),
    );
  }
}
```

（监听启动：与 mobile 版相同——`initState` 的 `addPostFrameCallback` 里 `beginListening()`，参照 `log_page_mobile.dart:19-32`。`_buildLogLine` 的级别色 switch 抄 mobile 版 `log_page_mobile.dart:123-129`。）

`log_page.dart` 壳加 `tvUI: LogPageTv()`。

- [ ] **Step 4: 跑测试与回归**

Run: `flutter test test/ui/log/ && flutter analyze`
Expected: PASS / 无新增告警

- [ ] **Step 5: Commit**

```bash
git add lib/src/ui/log/ test/ui/log/
git commit -m "feat(tv): 新增 TV 日志页（自动滚底+操作行+过滤对话框）"
```

---

### Task 11: 首焦管理、全局回归与 TV 验证清单

**Files:**
- Create: `lib/src/ui/widgets/tv/tv_focus_scope.dart`
- Modify: `lib/src/ui/main/tv/main_page_tv.dart`（content 区包 TvFocusScope）
- Create: `docs/superpowers/tv-verify-checklist.md`（手动验证清单）
- Test: `test/ui/widgets/tv/tv_focus_scope_test.dart`

**Interfaces:**
- Consumes: Task 3 组件、Task 4 `MainPageTv`
- Produces: `TvFocusScope({required Widget child, FocusNode? initialFocus})`——postFrame 将焦点给 initialFocus（默认首个可聚焦后代）；方向键到来时若 `FocusManager.instance.primaryFocus == null` 则恢复首焦。

- [ ] **Step 1: 写失败测试**

```dart
testWidgets('无可聚焦后代时不抛错；有则首帧后自动聚焦第一个', (tester) async {
  await tester.pumpWidget(_boilerplate(
    const TvFocusScope(child: Column(children: [TvCard(child: Text('a')), TvCard(child: Text('b'))])),
  ));
  await tester.pumpAndSettle();
  // 第一个 TvCard 获得焦点
  expect(
    Focus.of(tester.element(find.text('a'))).hasFocus, isTrue);
});

testWidgets('焦点被清空后按方向键恢复首焦', (tester) async {
  // pump 同上 → primaryFocus.unfocus() → pump → sendKeyEvent(arrowDown) → pump
  // 断言焦点回到第一个 TvCard
});
```

- [ ] **Step 2: 运行确认失败**

Run: `flutter test test/ui/widgets/tv/tv_focus_scope_test.dart`
Expected: FAIL

- [ ] **Step 3: 实现 TvFocusScope**

```dart
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// TV 首焦管理：进入页面自动聚焦首个可聚焦项；焦点丢失后按方向键自动恢复。
class TvFocusScope extends StatefulWidget {
  final Widget child;
  final FocusNode? initialFocus;
  const TvFocusScope({super.key, required this.child, this.initialFocus});
  @override
  State<TvFocusScope> createState() => _TvFocusScopeState();
}

class _TvFocusScopeState extends State<TvFocusScope> {
  final FocusNode _scopeNode = FocusNode(debugLabel: 'tv-scope');
  FocusNode? _firstFocusable;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusFirst());
  }

  void _focusFirst() {
    if (!mounted) return;
    final target = widget.initialFocus ??
        _scopeNode.descendants.firstWhereOrNull((n) => n.canRequestFocus);
    target?.requestFocus();
  }

  @override
  void dispose() {
    _scopeNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _scopeNode,
      canRequestFocus: false,
      onKeyEvent: (node, event) {
        // 焦点完全丢失（如焦点节点被移除）时，方向键恢复首焦
        if (FocusManager.instance.primaryFocus == null &&
            event is KeyDownEvent &&
            const {LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown,
                   LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight}
                .contains(event.logicalKey)) {
          _focusFirst();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: widget.child,
    );
  }
}
```

（`firstWhereOrNull` 需 `import 'package:collection/collection.dart'`——已在依赖中；`descendants.firstWhereOrNull(...)` 返回可空。）

`main_page_tv.dart` 的 `Expanded(child: navigationShell)` 改为 `Expanded(child: TvFocusScope(child: navigationShell))`。

- [ ] **Step 4: 全量回归**

Run: `flutter analyze && flutter test && flutter build apk --debug --target-platform android-arm64`
Expected: analyze 零新增告警；全部测试 PASS；APK 构建成功

- [ ] **Step 5: 写 TV 手动验证清单**

`docs/superpowers/tv-verify-checklist.md` 内容（要点）：Android TV emulator（`avdmanager create avd -n tv -d "tv_1080p" -k "system-images;android-34;google_apis;x86_64"`）安装 APK → 桌面 banner 出现 → 遥控器方向键全流程：rail 切换 / 首页开关（VPN 授权对话框 D-pad 确认）/ 节点选择 / Web 导入（同局域网手机浏览器 POST）/ 设置切换主题 / 日志滚动；返回键逐级弹栈；盒子真机复验（重点：VPN Service、非标准 launcher 的 banner 显示、uiMode 误判设备回退手机 UI 的表现）。

- [ ] **Step 6: Commit**

```bash
git add lib/src/ui/widgets/tv/ lib/src/ui/main/tv/ test/ui/widgets/tv/ docs/superpowers/tv-verify-checklist.md
git commit -m "feat(tv): 新增 TvFocusScope 首焦管理与 TV 手动验证清单"
```

---

## 收尾（全部任务完成后）

- `flutter analyze && flutter test` 全绿；`detect_changes({repo: "clash_sing_app", scope: "compare", base_ref: "main"})` 复核影响面仅为预期新增 + 少量既有文件加参。
- 版本发布仍走现有 `release.yml`（单 APK，产物不变），无需改 CI。
