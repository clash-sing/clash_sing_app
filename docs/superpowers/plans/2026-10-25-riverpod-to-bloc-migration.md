# Riverpod → flutter_bloc 全量迁移实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将 clash_sing_app 的状态管理从 riverpod 全量迁移到 flutter_bloc（Cubit 模式，对齐 fff_vpn），最终从 pubspec 移除 riverpod 三件套。

**Architecture:** 每个 feature 一个 Cubit（`lib/src/blocs/<feature>/<feature>_cubit.dart` + `_state.dart`，手写 Equatable + copyWith），GetIt 注入，Cubit 间协作 `sl<VpnBloc>().add(...)`；内核流数据统一收口进 VpnBloc state；分 5 阶段渐进，每阶段结束 App 可编译、测试全绿。

**Tech Stack:** Flutter / flutter_bloc 9.1 / get_it 9.2 / equatable 3.0 / build_runner（仅 freezed/json_serializable 保留）。测试不引入 bloc_test / mockito——手写 fake + 普通断言（与 `test/blocs/vpn/vpn_bloc_test.dart` 一致）。

**Spec:** `docs/superpowers/specs/2026-10-25-riverpod-to-bloc-migration-design.md`（执行者需同时阅读；该文件接替 2026-10-18 文档的 Phase 2–5 规划）

## Global Constraints

- 每任务完成标准：`flutter analyze` 0 error + `flutter test` 全绿（工作目录 `D:\projs_dg\clash_sing_app`）
- 代码注释与 git commit 消息使用**简体中文**
- Cubit 目录：`lib/src/blocs/<feature>/<feature>_cubit.dart` + `<feature>_state.dart`；状态类 `final class XxxState extends Equatable` + 手写 `copyWith` + `props`（对齐 `lib/src/blocs/vpn/vpn_state.dart` 模板）
- **行为等价**：不改 UI 布局/文案/交互；疑似缺陷保持原行为并加 `// TODO(迁移)` 注释
- 生成文件不可手改：删除 `@riverpod` 注解源文件时同步删除对应 `.g.dart`
- **依赖现状**：`flutter_sing_box: ^3.0.1`，`dependency_overrides` 为注释态（插件已发布）；迁移期间不推 tag / 不触发 release
- Windows 下 build_runner 前若 `.dart_tool` 被锁：先排查残留 `flutter_tester` / `dart` 进程再 `flutter clean`
- riverpod 与 bloc 允许共存，但共存面必须单调递减（每任务后 grep `lib/` 下 riverpod 引用数不增加）
- **测试风格**：不新增 `bloc_test` / `mockito` 依赖；存储测试用 `SettingsStorage.mockInit()`（MemoryStorage）；Bloc/Cubit 测试用构造注入 + 手写 fake（`test/helpers/fake_flutter_sing_box.dart` 已有 `FakeFlutterSingBox`）
- 阶段末任务标注【阶段验收】：额外执行三端手动冒烟（Android 手机/TV、Windows）+ GitNexus `detect_changes(scope: "compare", base_ref: "main", repo: "clash_sing_app")`，然后暂停向用户报告

## Review Focus

1. **TV 焦点导航对重建敏感**——BlocBuilder 粒度过粗导致焦点丢失。测试：改写 TV 页测试时保留焦点断言；实现时用 `buildWhen` / `BlocSelector` 收窄。→ Task 6/10
2. **SettingsCubit 初始加载竞态**（MaterialApp 首帧读到默认值 → 主题闪白）。测试：Task 1 断言构造后 `state.themeMode` 即为持久化值（同步读取）。→ Task 1
3. **ProfileCubit 与 VpnBloc 协作三分支**（运行中 reload / stopped 静默 / 删除后无选中且运行中 stop）。测试：Task 5 覆盖三分支。→ Task 5
4. **`.g.dart` 幽灵残留**（删注解漏删生成物 → 编译错误）。验证：每任务删除步骤后 `git status`；Task 19 全量 grep。→ Task 19
5. **Cubit 泄漏**（对话框级 Cubit 未 close）。测试：Task 13 验证 dialog 关闭后 `AddRuleCubit` 自动 close。→ Task 13

---

### Task 1: SettingsCubit 三件套（样板任务）

**Files:**
- Create: `lib/src/blocs/settings/settings_state.dart`
- Create: `lib/src/blocs/settings/settings_cubit.dart`
- Test: `test/blocs/settings/settings_cubit_test.dart`
- Modify: `lib/src/injection.dart`（注册 `sl<SettingsCubit>()`）

**Interfaces:**
- Consumes: `SettingsStorage()`（单例；`themeMode`、`appLanguage` getter/setter；测试用 `SettingsStorage.mockInit()`）
- Produces:
  - `final class SettingsState extends Equatable`：字段 `ThemeMode themeMode`、`Locale? locale`、`bool minimizeToTray`、`bool allowInsecureConnections`、`bool keepProxyOnExit`、`bool autoCheckUpdate`（字段对齐 SettingsStorage 现有 getter）+ `copyWith` + `props`
  - `SettingsCubit`：构造时同步读全部字段（`loadSettings()` 在构造体内调用）；`void updateThemeMode(ThemeMode)`；`void updateLocale(Locale?)`；`void updateMinimizeToTray(bool)`；`void updateAllowInsecureConnections(bool)`；`void updateKeepProxyOnExit(bool)`；`void updateAutoCheckUpdate(bool)`
  - GetIt：`sl<SettingsCubit>()`

- [ ] **Step 1: 写失败测试**（`test/blocs/settings/settings_cubit_test.dart`，`setUp` 先 `SettingsStorage.mockInit()`）

```dart
// 断言：
// 1) 构造后首帧同步可用：SettingsStorage().themeMode = ThemeMode.dark 后 new SettingsCubit()
//    → cubit.state.themeMode == ThemeMode.dark（无闪白）
// 2) updateThemeMode(ThemeMode.light) → state.themeMode == light 且 SettingsStorage().themeMode == light
// 3) updateLocale(const Locale('en')) → state.locale 与 SettingsStorage().appLanguage 均为 en
// 4) updateLocale(null) → state.locale == null
```

- [ ] **Step 2: 运行测试确认失败** — Run: `flutter test test/blocs/settings/settings_cubit_test.dart`，Expected: FAIL（类不存在）
- [ ] **Step 3: 实现 state + cubit + injection 注册** — updateXxx 一律先写 storage 再 emit
- [ ] **Step 4: 运行测试确认通过** — Run: `flutter test test/blocs/settings/settings_cubit_test.dart`，Expected: PASS
- [ ] **Step 5: `flutter analyze` 0 error + `flutter test` 全绿**
- [ ] **Step 6: Commit** — `git add -A && git commit -m "阶段0：新增 SettingsCubit（含测试与依赖注册）"`

### Task 2: TvDetect 静态化（删除 isTvProvider）

**Files:**
- Modify: `lib/src/tv/tv_detect.dart`（删 `@riverpod bool isTv(...)` 与 riverpod import/part）
- Delete: `lib/src/tv/tv_detect.g.dart`
- Modify: `lib/main.dart`、`lib/src/ui/widgets/responsive_layout.dart`
- Modify: `test/tv/tv_detect_test.dart` + 所有 import `tv_detect.dart` 的测试（home/main/proxies/settings/subs 系列 TV 测试 + responsive_layout_tv_test）

**Interfaces:**
- Produces: `bool get TvDetectService.instance.isTv`（已存在，无需新增）
- Consumes: 无

- [ ] **Step 1: 全局搜索 `isTvProvider` 消费点** — Run: `grep -rn "isTvProvider" lib test`，记录清单（计划估计 10 处：main、responsive_layout、8 测试）
- [ ] **Step 2: 改写 `test/tv/tv_detect_test.dart`**（删 ProviderScope/override，直接断言 `TvDetectService.fresh()` 行为）
- [ ] **Step 3: 跑测试确认失败** — Run: `flutter test test/tv/`，Expected: FAIL（编译错误：isTvProvider 已不存在）
- [ ] **Step 4: 实现**：`tv_detect.dart` 去 riverpod 化；所有 `ref.watch(isTvProvider)` → `TvDetectService.instance.isTv`；删除 `tv_detect.g.dart`
- [ ] **Step 5: `flutter test` 全绿 + `grep -r "isTvProvider" lib test` 零结果**
- [ ] **Step 6: Commit** — `阶段0：TvDetect 静态化，移除 isTvProvider`

### Task 3: MaterialApp 切换到 SettingsCubit

**Files:**
- Modify: `lib/main.dart`（`MultiBlocProvider` 加 SettingsCubit；`_MyAppState` 由 `ConsumerStatefulWidget` 改 `StatefulWidget`；MaterialApp 由 `BlocBuilder<SettingsCubit, SettingsState>` 包裹，`themeMode`/`locale` 读 state）
- Modify: `lib/src/ui/settings/mobile/settings_page_mobile.dart`、`lib/src/ui/settings/tv/settings_page_tv.dart`（theme/locale 改 `context.read<SettingsCubit>().updateXxx`；若为 ConsumerWidget 改 StatelessWidget）
- Delete: `lib/src/vm/theme_notifier.dart` + `.g.dart`、`lib/src/vm/locale_notifier.dart` + `.g.dart`
- Modify: `test/ui/settings/settings_page_tv_test.dart`（`themeProvider.overrideWithValue` 改为 `BlocProvider.value` 注入真实/假 SettingsCubit）

**Interfaces:**
- Consumes: Task 1 的 `SettingsCubit`
- Produces: widget 树 `ProviderScope > MultiBlocProvider[VpnBloc, SettingsCubit] > MyApp`（后续任务依赖此树挂 BlocProvider）

- [ ] **Step 1: 改写 settings_page_tv_test**（Focus：断言切换主题后 SettingsStorage 被写入；mock 用 `class _FakeSettingsCubit extends Cubit<SettingsState>` 或真实 SettingsCubit + MemoryStorage）
- [ ] **Step 2: 跑测试确认失败**
- [ ] **Step 3: 实现 main.dart + 两个 settings 页 + 删两个 notifier 及 .g.dart**
- [ ] **Step 4: `flutter analyze` + `flutter test` 全绿 + 手动冒烟（切主题/切语言即时生效，无闪白）**
- [ ] **Step 5:【阶段验收】三端冒烟 + GitNexus detect_changes → Commit** — `阶段0：MaterialApp 切换 SettingsCubit，删除 Theme/Locale Notifier`

### Task 4: notification_permission 函数化

**Files:**
- Modify: `lib/src/utils/notification_permission.dart`（provider → `Future<bool> requestNotificationPermissionIfNeeded()`，逻辑原样搬移）
- Modify: `lib/src/ui/home/mobile/home_connect.dart`、`lib/src/ui/home/tv/home_page_tv.dart`

**Interfaces:**
- Produces: `Future<bool> requestNotificationPermissionIfNeeded()`
- Consumes: 无

- [ ] **Step 1: 实现**（纯机械替换；`grep -rn "notificationPermissionProvider\|notification_permission" lib test` 确认无遗漏消费方）
- [ ] **Step 2: `flutter analyze` + `flutter test` 全绿 + grep 零结果**
- [ ] **Step 3: Commit** — `阶段0：notification_permission 函数化`

### Task 5: ProfileCubit 三件套

**Files:**
- Create: `lib/src/blocs/profile/profile_state.dart`、`lib/src/blocs/profile/profile_cubit.dart`
- Test: `test/blocs/profile/profile_cubit_test.dart`
- Modify: `lib/src/injection.dart`

**Interfaces:**
- Consumes: `sl<VpnBloc>()`（或构造注入 `VpnBloc? vpnBloc`）、`ProfileStorage()`、`MergeSingboxConfig.merge()`
- Produces:
  - `final class ProfileState extends Equatable`：`int profileId` + copyWith + props
  - `ProfileCubit`：构造读 `ProfileStorage().getSelectedProfile()`；`Future<void> select(int profileId)`；`Future<void> deleteSelected()`；逻辑逐行对齐 `StateWrapperVM.onSelectSubscription/onDeleteSubscription`（`onDelete` 中 profile != null 分支保留 profileId 的非常规行为保持原样 + `// TODO(迁移)`）
  - VPN 联动：`state.proxyState is ProxyStarted` 时 → `sl<VpnBloc>().add(VpnReloadRequested())`；无选中且运行中 → `add(VpnStopRequested())`

- [ ] **Step 1: 写失败测试**（手写 `class _FakeVpnBloc extends VpnBloc`：override `state` getter 返回可设置的 VpnState、override `add` 记录事件；构造传 `FakeFlutterSingBox`）：

```dart
// 1) select(3) 且 proxyState=ProxyStarted() → 记录到 VpnReloadRequested，state.profileId==3
// 2) select(3) 且 proxyState=ProxyStopped() → 无 Vpn 事件，ProfileStorage 选中项为 3
// 3) deleteSelected() 且无选中、proxyState=ProxyStarted() → 记录到 VpnStopRequested，profileId==0
```

- [ ] **Step 2: 跑测试确认失败**
- [ ] **Step 3: 实现 cubit + state + 注册**
- [ ] **Step 4: 跑测试确认通过 + analyze + 全量 test**
- [ ] **Step 5: Commit** — `阶段1：新增 ProfileCubit`

### Task 6: home 页消费方迁移（StateWrapperVM → VpnBloc/ProfileCubit）

**Files:**
- Modify: `lib/src/ui/home/mobile/home_page_mobile.dart`、`lib/src/ui/home/tv/home_page_tv.dart`、`lib/src/ui/home/mobile/home_connect.dart`、`lib/src/ui/home/vm/home_connect_vm.dart`（VM 内部 `ref.watch(stateWrapperVMProvider)` → `sl<VpnBloc>()` / `sl<ProfileCubit>()`，VM 骨架暂留）
- Modify: `test/ui/home/home_page_tv_test.dart`（`_FakeStateWrapperVM` → `BlocProvider.value` 注入 fake VpnBloc + ProfileCubit）

**Interfaces:**
- Consumes: Task 5 `ProfileCubit`、`VpnBloc`
- Produces: UI 消费样板——状态 `BlocBuilder<VpnBloc, VpnState>(buildWhen: 收窄到所读字段)`；操作 `context.read<ProfileCubit>().select(id)` / `context.read<VpnBloc>().add(...)`

- [ ] **Step 1: 改写 home_page_tv_test**（保留焦点断言）
- [ ] **Step 2: 跑测试确认失败**
- [ ] **Step 3: 改造四个 lib 文件**
- [ ] **Step 4: `flutter test` 全绿 + TV 焦点导航冒烟（阶段验收时统一做）**
- [ ] **Step 5: Commit** — `阶段1：home 页迁移至 VpnBloc/ProfileCubit`

### Task 7: subs/subscription 消费方迁移

**Files:**
- Modify: `lib/src/ui/subs/tv/subs_page_tv.dart`、`lib/src/ui/subs/tv/web_import_page_tv.dart`、`lib/src/ui/subs/vm/subs_vm.dart`、`lib/src/ui/subscription/vm/add_subscription_vm.dart`、`lib/src/ui/widgets/mobile/subscription_item.dart`、`lib/src/ui/widgets/mobile/subscription_item_vm.dart`
- Modify: `test/ui/subs/subs_page_tv_test.dart`、`test/ui/subs/web_import_page_tv_test.dart`

**Interfaces:** 同 Task 6 样板（VM 内部替换引用，骨架不动）

- [ ] **Step 1: 改写两个 TV 测试 → Step 2: 确认失败 → Step 3: 改造六个文件 → Step 4: 全量 test**
- [ ] **Step 5: Commit** — `阶段1：subs/subscription 页迁移至 VpnBloc/ProfileCubit`

### Task 8: 其余消费方迁移 + 删除 StateWrapperVM

**Files:**
- Modify: `lib/src/ui/proxies/vm/proxies_page_vm.dart`、`lib/src/ui/append_rules/vm/append_rules_vm.dart`（`applyAppendRules` → `sl<ProfileCubit>().select(id)`）、`lib/src/vm/group_vm.dart`、`lib/src/ui/settings/mobile/settings_page_mobile.dart`、`lib/src/ui/settings/tv/settings_page_tv.dart`、`lib/src/ui/home/vm/home_proxies_vm.dart`
- Modify: `test/ui/proxies/proxies_page_tv_test.dart`、`test/ui/settings/settings_page_tv_test.dart`、`test/ui/main/main_page_tv_test.dart`
- Delete: `lib/src/vm/state_wrapper_vm.dart` + `state_wrapper_vm.g.dart`

- [ ] **Step 1: 三个测试改写 → Step 2: 确认失败 → Step 3: 改造文件 → Step 4: 删 state_wrapper_vm 两文件 → Step 5: `grep -rn "stateWrapperVM\|StateWrapperVM" lib test` 零结果 + 全量 test**
- [ ] **Step 6:【阶段验收】三端冒烟 + GitNexus detect_changes → Commit** — `阶段1：移除 StateWrapperVM，全部消费方迁移完成`

### Task 9: HomeProxiesCubit + home_proxies 改造

**Files:**
- Create: `lib/src/blocs/home/home_proxies_state.dart`、`lib/src/blocs/home/home_proxies_cubit.dart`
- Test: `test/blocs/home/home_proxies_cubit_test.dart`
- Modify: `lib/src/ui/home/mobile/home_proxies.dart`
- Delete: `lib/src/ui/home/vm/home_proxies_vm.dart` + `.g.dart`

**Interfaces:**
- Consumes: `sl<VpnBloc>()`（groups 数据不进 Cubit，UI 直接 `BlocBuilder<VpnBloc>` 读 `state.groups`）
- Produces: `HomeProxiesCubit` 持页面级状态（字段/方法从原 `home_proxies_vm.dart` 原样提取：排序模式、展开 tag 等）

- [ ] **Step 1: 读原 VM 提取状态字段与方法** → **Step 2: 写失败 cubit 测试** → **Step 3: 确认失败** → **Step 4: 实现 + 页面改双层 BlocBuilder（VpnBloc.groups 外层、HomeProxiesCubit 局部）+ 删 VM** → **Step 5: 全量 test** → **Step 6: Commit** — `阶段2：HomeProxiesCubit`

### Task 10: ProxiesCubit + proxies 页迁移

**Files:**
- Create: `lib/src/blocs/proxies/proxies_state.dart`、`proxies_cubit.dart`
- Test: `test/blocs/proxies/proxies_cubit_test.dart`
- Modify: `lib/src/ui/proxies/mobile/proxies_page_mobile.dart`、`lib/src/ui/proxies/tv/proxies_page_tv.dart`
- Modify: `test/ui/proxies/proxies_page_tv_test.dart`
- Delete: `lib/src/ui/proxies/vm/proxies_page_vm.dart` + `.g.dart`

**Interfaces:** 同 Task 9 双层结构；`ProxiesCubit` 持排序/展开/URL-test 触发（`sl<VpnBloc>().add(VpnUrlTest(...))`）

- [ ] **Step 1-6: 测试改写（保 TV 焦点断言）→ 失败 → 实现 → 全量 test → Commit** — `阶段2：ProxiesCubit 迁移 proxies 页`

### Task 11: clash_mode_switch、network_speed_chart 改造 + 删 GroupVM

**Files:**
- Modify: `lib/src/ui/home/mobile/clash_mode_switch.dart`（`BlocBuilder<VpnBloc>` 读 `state.clashMode`；切换 `add(VpnClashModeChanged(...))`）
- Modify: `lib/src/ui/home/mobile/network_speed_chart.dart`（保持未挂载：`connectedStreamProvider` → `BlocBuilder<VpnBloc>` 读 `state.clientStatus`；`logStreamProvider` → 组件内订阅 `sl<FlutterSingBox>().logStream`；加 `// TODO(迁移): 待恢复挂载`）
- Delete: `lib/src/vm/group_vm.dart` + `.g.dart`（前置：Task 9/10 已消除消费者）

- [ ] **Step 1: 实现三处改造 → Step 2: `grep -rn "groupStreamProvider\|GroupVM\|connectedStreamProvider\|clashModeStreamProvider" lib` 仅剩 sing_box_providers.dart 自身 → Step 3: 全量 test → Step 4: Commit** — `阶段2：clash_mode_switch/网速图数据源切换，删 GroupVM`

### Task 12: FlutterSingBox GetIt 化收尾 + 删 sing_box_providers.dart

**Files:**
- Modify: `lib/src/ui/global_settings/vm/global_settings_vm.dart`、`lib/src/vm/windows_service_vm.dart`（`ref.watch(flutterSingBoxProvider)` → `sl<FlutterSingBox>()`）
- Delete: `lib/src/common/sing_box_providers.dart`

- [ ] **Step 1: 两处替换 → Step 2: `grep -rn "sing_box_providers\|flutterSingBoxProvider\|proxyStateStreamProvider\|logStreamProvider" lib test` 零结果 → Step 3: analyze + 全量 test**
- [ ] **Step 4:【阶段验收】三端冒烟（连接状态实时刷新、模式切换、TV 代理组浏览）+ GitNexus detect_changes → Commit** — `阶段2：删除 sing_box_providers.dart，内核流全部收口 VpnBloc`

### Task 13: AddRuleCubit + AppendRulesCubit（append_rules）

**Files:**
- Create: `lib/src/blocs/append_rules/add_rule_cubit.dart` + `add_rule_state.dart`、`append_rules_cubit.dart` + `append_rules_state.dart`
- Test: `test/blocs/append_rules/add_rule_cubit_test.dart`、`append_rules_cubit_test.dart`
- Modify: `lib/src/ui/append_rules/append_rules_page.dart`、`mobile/append_rules_page_mobile.dart`、`mobile/add_rule_dialog.dart`、`mobile/original_rule_item.dart`
- Delete: `lib/src/ui/append_rules/vm/` 整目录（4 文件）

**Interfaces:**
- Consumes: `sl<ProfileCubit>()`
- Produces:
  - `AddRuleCubit`：state `AppendRuleTarget target`、`RuleConfig inputConfig`、`String? ruleValue`；方法 `updateTarget/updateRuleConfig/updateRuleValue/AppendRule? submit()`；`GlobalKey<FormState>` 留在 dialog widget state
  - `AppendRulesCubit`：state `List<int> indices/selectedIndices`、`List<Rule> rules`；方法 `toggle/deleteSelected/afterAdd/selectAll/deselectAll/applyAppendRules`
  - 协作：dialog 关闭时 `context.read<AppendRulesCubit>().afterAdd(rule)`
  - 作用域：`AddRuleCubit` 的 BlocProvider 在 dialog 内部；`AppendRulesCubit` 页面级

- [ ] **Step 1: 两个 cubit 失败测试**（submit 类型转换：number→int、boolean→bool；afterAdd 插首位）
- [ ] **Step 2: 确认失败 → Step 3: 实现 + 四页面改造 + 删 vm/ 目录**
- [ ] **Step 4: widget 测试验证 dialog 关闭后 AddRuleCubit 自动 close + 全量 test**
- [ ] **Step 5: Commit** — `阶段3：append_rules 迁移双 Cubit`

### Task 14: GlobalSettingsCubit

**Files:** Create: `lib/src/blocs/global_settings/` 三件套；Modify: `global_settings_page.dart`、`mobile/global_settings_page_mobile.dart`；Delete: `ui/global_settings/vm/` 2 文件
**Interfaces:** state/方法从 `global_settings_vm.dart` 原样提取（数据源已是 GetIt，Task 12 完成）

- [ ] **Step 1-5: 失败测试（设置项读写持久化断言）→ 实现 → 全量 test → Commit** — `阶段3：GlobalSettingsCubit`

### Task 15: SplitTunnelingCubit

**Files:** Create: `lib/src/blocs/split_tunneling/` 三件套；Modify: `split_tunneling_page.dart`、mobile/desktop 两变体；Delete: `ui/split_tunneling/vm/` 3 文件（含 `appIconProvider`，能力并入 Cubit state）
**Interfaces:** `SplitTunnelingState` 含应用图标列表 + 选择集合；方法对齐原 VM

- [ ] **Step 1-5: 同样板 → Commit** — `阶段3：SplitTunnelingCubit`

### Task 16: SubsCubit

**Files:** Create: `lib/src/blocs/subs/` 三件套；Modify: `subs_page.dart`、`subs_page_mobile.dart`、`subs_page_tv.dart`、`web_import_page_tv.dart`；Delete: `ui/subs/vm/` 2 文件
**Interfaces:** 消费 `sl<ProfileCubit>()`

- [ ] **Step 1-5: 同样板 → Commit** — `阶段3：SubsCubit`

### Task 17: AddSubscriptionCubit + SubscriptionItemCubit

**Files:** Create: `lib/src/blocs/subscription/` 两个 Cubit 三件套；Modify: `subscription_page.dart`、`subscription_page_mobile.dart`、`ui/widgets/mobile/subscription_item.dart`；Delete: `ui/subscription/vm/` 2 文件 + `ui/widgets/mobile/subscription_item_vm.dart` 2 文件
**Interfaces:** `SubscriptionItemCubit` 挂在 item widget 级 BlocProvider（profileId 由创建处传入）

- [ ] **Step 1-5: 同样板 → Commit** — `阶段3：subscription 双 Cubit`

### Task 18: HomeConnectCubit + WindowsServiceCubit（home 收尾）

**Files:**
- Create: `lib/src/blocs/home/home_connect_cubit.dart` + state、`lib/src/blocs/windows_service/windows_service_cubit.dart` + state；Test: 两个 cubit 测试
- Modify: `home_connect.dart`（VM 消费 → Cubit）、`home_page_mobile.dart`
- Delete: `ui/home/vm/home_connect_vm.dart` + `.g.dart`、`lib/src/vm/windows_service_vm.dart` + `.g.dart`

**Interfaces:** `HomeConnectCubit` 方法对齐 `home_connect_vm`（VPN 操作全走 `sl<VpnBloc>().add(...)`）；`WindowsServiceCubit` state 从原 VM 提取

- [ ] **Step 1-5: 失败测试 → 实现 → 全量 test →【阶段验收】三端冒烟 + GitNexus → Commit** — `阶段3：home 收尾，全部 VM Cubit 化完成`

### Task 19: 清场与全量回归

**Files:**
- Modify: `lib/main.dart`（删 `ProviderScope`、`flutter_riverpod` / `riverpod_annotation` import）
- Delete: `lib/src/vm/` 目录残留（确认空后删目录）
- Modify: `pubspec.yaml`（移除 `flutter_riverpod`、`riverpod_annotation`、`riverpod_generator`；`analysis_options.yaml` 若有 riverpod_lint 一并移除）
- Modify: `CLAUDE.md`（状态管理段落更新为已完成迁移；代码生成段落去掉 riverpod）

- [ ] **Step 1: 删 ProviderScope + 清空 vm/ 目录**
- [ ] **Step 2: 移除 pubspec 依赖 + `flutter pub get`**
- [ ] **Step 3: build_runner 全量重跑** — Run: `dart run build_runner build`（若 `.dart_tool` 被锁：先杀残留 test 进程）
- [ ] **Step 4: 零残留验证** — Run: `grep -rE "riverpod|ref\.watch|ref\.read|ProviderScope|ConsumerState|ConsumerWidget|AsyncValue" lib test`，Expected: 0 结果；`git status` 确认无孤儿 `.g.dart`
- [ ] **Step 5: `flutter analyze` 0 error + `flutter test` 全绿**
- [ ] **Step 6:【最终验收】三端冒烟清单 + GitNexus detect_changes 对比 main**
- [ ] **Step 7: Commit** — `阶段4：移除 riverpod 全部依赖，迁移完成`
