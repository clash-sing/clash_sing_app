# Riverpod → flutter_bloc 全量迁移设计（Phase 2+）

- 日期：2026-10-25
- 状态：已确认（用户 2026-10-25 批准；实施计划见 `docs/superpowers/plans/2026-10-25-riverpod-to-bloc-migration.md`）
- 涉及仓库：`clash_sing_app`（工作分支 `bloc`）
- 参考实现：`D:\projs_fff\fff_vpn`（flutter_bloc 9 + get_it，Cubit 为主）

## 0. 与 2026-10-18 文档的关系

本文件接替 `2026-10-18-riverpod-to-bloc-migration-design.md` 中 Phase 2–5 的规划，是该文档的细化与修订。2026-10-18 文档的 Slice 1（VpnBloc 基础设施与最小 UI 接入）已实现并保留其实现记录；其以下决策继续有效，本设计沿用：

- 测试**不引入** `bloc_test` / `mockito`：手写 fake + 普通断言（既有 `test/blocs/vpn/vpn_bloc_test.dart` 与 `test/helpers/fake_flutter_sing_box.dart` 即此风格）。
- 状态类手写：常驻状态 `final class XxxState extends Equatable` + `copyWith` + `props`；不引入 bloc 代码生成。
- `lib/src/` 代码根目录不重排。

本文件相对旧文档的修订（用户 2026-10-25 确认）：

1. **StateWrapperVM 不整体转为 StateWrapperCubit**，而是拆分：VPN 状态职责归 `VpnBloc`（Slice 1 已覆盖 proxyState/clashMode/groups/clientStatus 四流），选中订阅职责新建 `ProfileCubit`。
2. **Cubit 目录统一为 `lib/src/blocs/<feature>/`**（含 feature 级），旧文档的 `ui/<feature>/blocs/` 方案作废——对齐 fff_vpn 的集中式 `blocs/`。
3. **Theme + Locale 合并为单一 `SettingsCubit`**（对齐 fff_vpn 的 SettingsCubit），取代旧文档的 ThemeCubit / LocaleCubit 两个。
4. **`connectedStreamProvider` 不删除数据通路**：其数据源 `connectedStatusStream` 已由 VpnBloc 订阅为 `VpnState.clientStatus`；NetworkSpeedChart（当前被临时屏蔽）恢复时直接读 Bloc state，对齐 fff_vpn 的 `VpnState.traffic` 模式。
5. **`isTv` 不设 Cubit**：`TvDetectService.instance.isTv` 已存在且启动时一次性探测，直接静态读取。
6. **依赖状态修正**：`pubspec.yaml` 实际为 `flutter_sing_box: ^3.0.1` 且 `dependency_overrides` 为注释态（插件已发布）。迁移期间无 override 顾虑，CI 构建门禁不受影响。

## 1. 意图与动因

统一 `clash_sing_app` 与 `fff_vpn` 的状态管理框架为 flutter_bloc，消除两套状态管理带来的双重心智模型、代码模式与维护成本。fff_vpn 为目标蓝本：Cubit + GetIt（`sl<>`）注入 + UI 直连（BlocBuilder/BlocListener）。

## 2. 目标

- 所有状态持有者为 Cubit/Bloc，统一放 `lib/src/blocs/<feature>/<feature>_cubit.dart` + `<feature>_state.dart`（以 `lib/src/blocs/vpn/` 为结构模板）；`vm/` 目录概念废弃。
- Cubit 间协作统一 GetIt：`sl<VpnBloc>().add(VpnReloadRequested())` 模式（对齐 fff_vpn `SettingsCubit.updateBlockMode`）。
- riverpod 三件套（`flutter_riverpod` / `riverpod_annotation` / `riverpod_generator`）从 pubspec 移除，相关 `*.g.dart` 生成物清理，build_runner 全量重跑。
- 现有测试全部改写为 bloc 生态（手写 fake + 普通断言），行为等价。

## 3. 非目标（anti-goals）

- 不改 UI 布局、交互、文案——纯状态层等价替换。
- 不重排 `lib/src/` 整体结构（不引入 fff_vpn 的 `screens/`，blocs 不提升到 `lib/`）。
- 不动 `flutter_sing_box` 插件、`clash_sing_service`。
- 不移植 fff_vpn 特有业务（账户/商店/分享返利等）。
- 不新增功能；发现的疑似缺陷保持原行为并加 `// TODO(迁移)` 注释。

## 4. 约束

- **分阶段渐进**：每任务结束 `flutter analyze` 0 error + `flutter test` 全绿；每阶段结束 App 可编译、可手动冒烟；riverpod 与 bloc 允许共存，但共存面必须单调递减。
- **阶段验收**（用户参与）：Android 手机/TV、Windows 冒烟清单 + GitNexus `detect_changes(scope: "compare", base_ref: "main")`。
- 生成文件不可手改；代码注释与 commit 消息简体中文。
- Windows 下 build_runner 重跑注意残留 test 进程锁 `.dart_tool`（先查进程树再 clean）。
- 工作区约定：`main` 为默认分支，当前工作区在 `bloc` 分支，迁移期间不推 tag / 不触发 release。

## 5. 关键设计决策（已确认）

1. **目录**：`lib/src/blocs/<feature>/`，跟随 VpnBloc 现有位置；`vm/` 废弃。
2. **StateWrapperVM 拆分**（引用面最大：约 18 lib 文件 + 6 测试）：
   - VPN 状态职责 → 已由 VpnBloc 覆盖，消费方改读 `VpnBloc.state`。
   - 选中订阅职责 → 新建 `ProfileCubit`（`lib/src/blocs/profile/`）：读写 `ProfileStorage`、`MergeSingboxConfig.merge()` 后按运行状态 `sl<VpnBloc>().add(VpnReloadRequested())` / `VpnStopRequested()`。
3. **Theme + Locale + 设置项 → `SettingsCubit`**（`lib/src/blocs/settings/`）：构造时同步读 `SettingsStorage`；`updateXxx` 先写 storage 再 emit；MaterialApp 由 `BlocBuilder<SettingsCubit>` 驱动。
4. **isTv → 静态读取** `TvDetectService.instance.isTv`，删除 `isTvProvider` 与 `tv_detect.g.dart`；不设 Cubit。
5. **notificationPermissionProvider → util 纯函数** `Future<bool> requestNotificationPermissionIfNeeded()`。
6. **`sing_box_providers.dart` 整文件删除**：
   - `flutterSingBoxProvider` → GetIt 单例（`injection.dart` 已注册）。
   - proxyState / connected / group / clashMode 四条流 → VpnBloc 内部订阅，UI 改读 `VpnBloc.state`。
   - `logStreamProvider` → 唯一消费者 NetworkSpeedChart（当前屏蔽）：组件内局部订阅 `sl<FlutterSingBox>().logStream`；文件保持未挂载，加 `// TODO(迁移)`。
7. **代理组三 VM 归并**：GroupVM / HomeProxiesVM / ProxiesPageViewModel 数据源同为 groupStream → 统一改读 `VpnBloc.state.groups`；页面级逻辑（排序、展开、选中 outbound）归各自 Cubit。
8. **对话框级状态独立成 Cubit**：`AddRuleCubit` 挂在 dialog 内部 BlocProvider（关闭自动 close），`AppendRulesCubit` 页面级；`GlobalKey<FormState>` 留在 dialog widget state，不进 Cubit。
9. **测试策略**：手写 fake（`FakeFlutterSingBox` 已存在；Cubit 测试用构造注入 + override state getter/add 记录），不引入 `bloc_test`/`mockito`；存储类测试用 `SettingsStorage.mockInit()` 的 `MemoryStorage`。
10. **状态类**：`final class extends Equatable` + 手写 `copyWith`（哨兵区分显式 null，按需）。

## 6. 映射总表

| 现有（riverpod） | 迁移后 | 主要消费方改动 |
|---|---|---|
| `vm/state_wrapper_vm.dart` StateWrapperVM | 拆入 VpnBloc + 新建 `blocs/profile/profile_cubit.dart`，源文件删除 | 约 18 lib + 6 test 文件 |
| `vm/theme_notifier.dart` + `vm/locale_notifier.dart` | 合并 `blocs/settings/settings_cubit.dart` | main.dart、settings 页 mobile/tv |
| `vm/group_vm.dart` GroupVM | 删除，数据走 `VpnBloc.state.groups` | home_proxies、proxies_page_vm、home_proxies.dart |
| `vm/windows_service_vm.dart` | `blocs/windows_service/windows_service_cubit.dart` | home_page_mobile |
| `tv/tv_detect.dart` isTvProvider | 删除 provider，直接读 `TvDetectService.instance.isTv` | main.dart、responsive_layout + 8 个测试 |
| `utils/notification_permission.dart` | util 纯函数化 | home_connect、home_page_tv |
| `common/sing_box_providers.dart`（7 provider） | 整文件删除（去向见决策 6） | 8 个 lib 文件 |
| `ui/append_rules/vm/`（2 VM） | `blocs/append_rules/` 两个 Cubit（AddRuleCubit 对话框级、AppendRulesCubit 页面级） | append_rules 页 + add_rule_dialog |
| `ui/global_settings/vm/global_settings_vm.dart` | `blocs/global_settings/GlobalSettingsCubit` | global_settings 页 |
| `ui/home/vm/home_connect_vm.dart` | `blocs/home/HomeConnectCubit` | home_connect |
| `ui/home/vm/home_proxies_vm.dart` | `blocs/home/HomeProxiesCubit`（读 VpnBloc.groups） | home_proxies |
| `ui/proxies/vm/proxies_page_vm.dart` | `blocs/proxies/ProxiesCubit` | proxies 页 mobile/tv |
| `ui/split_tunneling/vm/`（VM + appIconProvider） | `blocs/split_tunneling/SplitTunnelingCubit` | split_tunneling 页 mobile/desktop |
| `ui/subs/vm/subs_vm.dart` | `blocs/subs/SubsCubit` | subs 页 + web_import |
| `ui/subscription/vm/add_subscription_vm.dart` | `blocs/subscription/AddSubscriptionCubit` | subscription 页 |
| `ui/widgets/mobile/subscription_item_vm.dart` | `blocs/subscription/SubscriptionItemCubit` | subscription_item |
| main.dart ProviderScope | 删除（最后阶段） | — |

## 7. 阶段划分（每阶段完成标准：analyze 0 error → test 全绿 → 手动冒烟 → GitNexus 回归 → 简体中文 commit）

- **阶段 0 地基与样板**：SettingsCubit（含测试）、TvDetect 静态化、notification util 化、main.dart 的 MaterialApp 切到 SettingsCubit。产出 Cubit+State+Test 三件套样板。
- **阶段 1 ProfileCubit 与 StateWrapperVM 迁移**（最大块）：新建 ProfileCubit + 测试；约 18 个消费文件改读 VpnBloc/ProfileCubit；6 个 TV 测试改 fake；删 state_wrapper_vm.dart。
- **阶段 2 代理组收口**：GroupVM/HomeProxiesVM/ProxiesPageViewModel → VpnBloc.groups + 页面 Cubit；clash_mode_switch、network_speed_chart 改造；删 sing_box_providers.dart。
- **阶段 3 feature 逐个迁移**：append_rules → global_settings → split_tunneling → subs/subscription → home 剩余 + windows_service，每个 feature 独立 commit。
- **阶段 4 清场**：删 ProviderScope、清 `vm/` 残留与全部 `*.g.dart` 生成物、pubspec 移除 riverpod 三件套、build_runner 全量重跑、三端全量冒烟、更新 CLAUDE.md。

## 8. 开放项（实施时决定）

- `logStream` 替代形态：局部 StreamBuilder / 组件内订阅（网速图当前屏蔽，恢复时定）。
- `HomeProxiesCubit` 与 `ProxiesCubit` 是否共享 state 定义。
- `WindowsServiceCubit` 状态集（安装/运行/错误三态还是更细）。
- `SubscriptionItemCubit` 的实例化方式（按 profileId 由创建处传入）。

## 9. 风险

- 阶段 1 引用面最大，TV 焦点导航对 widget 重建敏感——BlocBuilder 粒度必须细（优先 `buildWhen`/`BlocSelector`），逐页冒烟。
- 删 `riverpod_generator` 后 build_runner 重跑若不彻底，残留 `.g.dart` 会产生幽灵编译错误。
- 共存期 ProviderScope 与 BlocProvider 同树，注意 main.dart 包裹顺序（BlocProvider 在 ProviderScope 内侧，最终随阶段 4 一起删）。
- `VpnState` 高频 emit（clientStatus 流量），页面级消费必须收窄，避免无谓重建。
