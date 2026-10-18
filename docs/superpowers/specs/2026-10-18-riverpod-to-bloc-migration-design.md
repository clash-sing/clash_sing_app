# Riverpod → flutter_bloc 迁移设计（Slice 1：VPN 内核 Bloc）

- 日期：2026-10-18
- 状态：已评审；Slice 1 已实现（2026-10-18）
- 涉及仓库：`clash_sing_app`
- 参考实现：`D:\projs_fff\fff_vpn`（flutter_bloc 9 + get_it）

## 1. 背景与意图

`clash_sing_app` 当前使用 Riverpod 3 + `riverpod_generator`；`fff_vpn` 使用
flutter_bloc 9 + get_it。两个项目由同一人维护，状态管理框架不一致导致切换项目时
需要反复切换心智模型（`ref.watch` / `AsyncValue` ↔ `BlocBuilder` / `Cubit.state`）。

目标是让 `clash_sing_app` 完整对齐 `fff_vpn` 的状态管理架构：

- 状态管理统一用 `flutter_bloc`（Cubit 为主，事件驱动的场景用 Bloc）。
- 依赖注入统一用 `get_it`（`sl<T>()`）。
- 目录结构与命名对齐：`vm/` → `blocs/`、`XxxVM` → `XxxCubit`。
- 状态类手写（`Equatable` / `sealed class`），不引入 bloc 代码生成。
- UI 消费方式统一为 `BlocBuilder` / `BlocListener` / `BlocConsumer` /
  `context.watch` / `context.read`。

迁移范围较大，采用增量方式，先从内核层（`VpnBloc`）开始。本文件详细描述
Slice 1，并给出后续阶段的迁移顺序与约定。

### 成功标准

- `clash_sing_app` 中新的状态管理代码全部使用 flutter_bloc 风格，且与
  `fff_vpn` 的文件组织、命名、状态写法一致。
- `flutter analyze` 无新增告警，`flutter test` 全绿。
- Slice 1 完成后 App 行为不变：Home 启停可用；内核异常停止仍弹错误 SnackBar；
  正常停止不弹；不出现重复 SnackBar。

### 非目标

- 不在 Slice 1 迁移业务逻辑或修改 UI 行为。
- 不重写数据模型：`freezed` / `json_serializable` 保留。
- 不在 Slice 1 移除 Riverpod。迁移期间两套框架共存，按依赖顺序逐步替换。
- 不调整 `lib/src/` 这一代码根目录；只对齐状态管理相关的目录与命名。

### 反目标（即使技术上跑通也算失败）

- 为了“尽快删掉 Riverpod”而一次性大改，导致行为回归难以定位。
- 两套框架长期并存却没有明确的迁移顺序和完成标准。
- 在 Cubit 中继续保留 `AsyncValue` 或 Riverpod 类型，形成混合风格。

## 2. 关键决策（已确认）

| 决策 | 结论 |
|------|------|
| 目标框架 | `flutter_bloc`（Cubit 优先，复杂事件流用 Bloc） |
| DI | `get_it`，`final sl = GetIt.instance;` |
| 目录 | `lib/src/blocs/` 放跨 feature 的全局 Cubit；feature 内 `ui/<feature>/blocs/`（由现 `vm/` 改名） |
| 命名 | `XxxVM` → `XxxCubit`；事件驱动的保留 `XxxBloc` |
| 状态类 | 手写 `final class`；常驻数据类 `extends Equatable` + `copyWith` + `props`；表单流程用 `sealed class` |
| 代码生成 | 不引入 `bloc_generator` / freezed 的 bloc 状态生成 |
| 迁移方式 | 增量、按依赖从内核向外迁移；每个 slice 独立可编译、可测试、可提交 |
| Slice 1 是否接 UI | 是。根级错误监听 + Home 启停先接入 |

## 3. 总体迁移顺序

> 后续阶段只确定方向，细节在各阶段开始前单独设计。

### Phase 1（本设计）：基础设施 + VpnBloc + 最小 UI 接入

### Phase 2：内核派生链

按依赖顺序迁移，先解决 Riverpod 的“自动重算”语义：

1. `state_wrapper_vm.dart` → `state_wrapper_cubit.dart`
   - 订阅 `VpnBloc.stream` 获取 `ProxyState`；保留 `profileId` 与订阅选择逻辑。
2. `group_vm.dart` → `group_cubit.dart`
   - 依赖 `StateWrapperCubit` + `VpnBloc`（groups）+ `SubscriptionItemCubit`。
3. `home_proxies_vm.dart` → `home_proxies_cubit.dart`
4. `proxies_page_vm.dart` → `proxies_page_cubit.dart`
5. 删除 `common/sing_box_providers.dart` 中的 StreamProvider；
   所有内核命令改经 `VpnBloc`；`FlutterSingBox` 由 get_it 提供。
6. 迁移上述状态的 UI 消费方（home/outbounds/proxies 的 mobile/tv/desktop）。

### Phase 3：全局设置类

- `ThemeNotifier` → `ThemeCubit`
- `LocaleNotifier` → `LocaleCubit`
- `GlobalSettingsVM` → `GlobalSettingsCubit`
- `WindowsServiceVM` → `WindowsServiceCubit`
- `main.dart` 的 `ref.watch(themeProvider/localeProvider)` 改为
  `BlocBuilder<ThemeCubit>` / `BlocBuilder<LocaleCubit>` 或合并为 `AppSettingsCubit`。

### Phase 4：feature 级 VM

- Log、Subs、SubscriptionItem（family）、AddSubscription、SplitTunneling、
  AppendRules、AddRule、HomeConnect、TvDetect（`isTv`）、`appIcon`。
- family provider 的对应写法：
  - 页面内多实例 → 页面 `BlocProvider(create: ...)`；
  - 跨页共享 → get_it 单例 + `BlocProvider.value`；
  - 按 id 缓存的多实例 → 由上层 Cubit 持有 `Map<id, Cubit>`，或保持页面级创建。
  - 具体选择在该阶段按调用方数量决定。

### Phase 5：清理与收尾

- 移除 `flutter_riverpod` / `riverpod_annotation` / `riverpod_generator` 依赖与
  所有 `.g.dart` 生成物。
- 移除 `ProviderScope`，移除 `UncontrolledProviderScope` 测试写法。
- `lib/src/vm/` → `lib/src/blocs/`；feature 的 `vm/` → `blocs/`；
  类名统一为 `XxxCubit`。
- 更新 `CLAUDE.md` 的状态管理、代码生成、测试说明。
- 全局搜索确认无 `riverpod` / `ref.watch` / `AsyncValue` / `ProviderContainer` 残留。

## 4. Slice 1：基础设施与 VpnBloc

### 4.1 依赖

在 `pubspec.yaml` 增加（版本与 fff_vpn 对齐）：

```yaml
dependencies:
  flutter_bloc: ^9.1.1
  equatable: ^3.0.0
  get_it: ^9.2.1
```

不增加 `bloc_test`。单测使用 `expectLater(bloc.stream, emitsInOrder(...))`
与普通断言，保持与 fff_vpn 一致。

### 4.2 文件结构

```
lib/src/
├── injection.dart                # get_it 装配入口：final sl = GetIt.instance;
└── blocs/
    └── vpn/
        ├── vpn_bloc.dart         # VpnBloc + part 声明
        ├── vpn_event.dart        # sealed VpnEvent + 内部事件
        └── vpn_state.dart        # VpnState + copyWith
```

说明：

- `clash_sing_app` 的业务代码都在 `lib/src/` 下，因此 `blocs/` 与
  `injection.dart` 放在 `lib/src/`，不照搬 fff_vpn 的 `lib/blocs/` 根部。
- 后续 `lib/src/vm/` 整体改名为 `lib/src/blocs/`，本 slice 不重命名。

### 4.3 VpnBloc

构造函数注入 `FlutterSingBox? singBox`，默认从 get_it 取：

```dart
class VpnBloc extends Bloc<VpnEvent, VpnState> {
  final FlutterSingBox _singBox;
  bool _initialized = false;

  VpnBloc({FlutterSingBox? singBox})
      : _singBox = singBox ?? sl<FlutterSingBox>(),
        super(const VpnState()) {
    on<VpnInitRequested>(_onInit);
    on<VpnStartRequested>(_onStart);
    on<VpnStopRequested>(_onStop);
    on<VpnClashModeChanged>(_onSetClashMode);
    on<VpnOutboundChanged>(_onSetOutbound);
    on<VpnUrlTest>(_onUrlTest);
    on<VpnReloadRequested>(_onReload);
    on<VpnGroupExpandChanged>(_onSetGroupExpand);
    on<_VpnProxyStateUpdated>(_onProxyStateUpdated);
    on<_VpnClashModeUpdated>(_onClashModeUpdated);
    on<_VpnGroupUpdated>(_onGroupUpdated);
    on<_VpnClientStatusUpdated>(_onClientStatusUpdated);
    on<_VpnErrorOccurred>(_onError);
  }
```

#### 初始化与流订阅

`VpnInitRequested` 的处理：

1. 取消旧的 4 个订阅。
2. 标记 `_initialized = true`。
3. 订阅并转发为内部事件：
   - `_singBox.proxyStateStream` → `_VpnProxyStateUpdated`
   - `_singBox.clashModeStream` → `_VpnClashModeUpdated`
   - `_singBox.groupStream` → `_VpnGroupUpdated`
   - `_singBox.connectedStatusStream` → `_VpnClientStatusUpdated`
4. **不订阅 `logStream`**：日志有独立的暂停/恢复语义，保留给后续 Log 迁移，
   与 fff_vpn 不把日志放进 VpnBloc 的做法一致。

订阅统一走容错 helper：`connectedStatusStream` 在 Windows 平台未实现
（`FlutterSingBoxWindows` 没有 override，基类 getter 同步抛
`UnimplementedError`），因此同步异常与流内错误都只记 warning，不阻断其它
流的订阅；`clientStatus` 在 Windows 上保持 null。不要用 `Platform.isWindows`
硬编码，保持 Bloc 与平台无关，单测可用 fake 覆盖。

`close()` 取消全部订阅后调用 `super.close()`。

#### 初始化归属（与 fff_vpn 的刻意差异）

`FlutterSingBox().init()` 仍保留在 `main()` 中、`runApp` 之前：

- Windows 平台的 `init()` 负责释放内置二进制资产并清理残留系统代理，
  必须在首帧前完成。
- `VpnBloc` 不重复调用 `init()`；`VpnInitRequested` 只负责标记就绪与订阅。

#### 命令事件

| 事件 | 调用 |
|------|------|
| `VpnStartRequested` | `_singBox.startVpn()` |
| `VpnStopRequested` | `_singBox.stopVpn()` |
| `VpnClashModeChanged(mode)` | `_singBox.setClashMode(mode)` |
| `VpnOutboundChanged(group, outbound)` | `_singBox.selectOutbound(groupTag: ..., outboundTag: ...)` |
| `VpnUrlTest(group)` | `_singBox.urlTest(groupTag: group)` |
| `VpnReloadRequested` | `_singBox.serviceReload()` |
| `VpnGroupExpandChanged(group, isExpand)` | `_singBox.setGroupExpand(groupTag: ..., isExpand: ...)` |

统一通过 `_run` 执行：

```dart
Future<void> _run(Future<void> Function() action, String label) async {
  if (!_initialized) {
    AppLogger.e('VpnBloc $label 失败：未初始化');
    add(_VpnErrorOccurred(StateError('VpnBloc 未初始化')));
    return;
  }
  try {
    await action();
  } catch (e) {
    AppLogger.e('VpnBloc $label 异常：$e', error: e);
    add(_VpnErrorOccurred(e));
  }
}
```

`setGroupExpand` 是 `clash_sing_app` 比 fff_vpn 多出的内核命令，
一并纳入 VpnBloc，避免后续 Proxies 迁移时又出现直连插件。

#### 状态

```dart
const _unset = Object();

final class VpnState {
  final ProxyState proxyState;
  final ClientClashMode? clashMode;
  final List<ClientGroup>? groups;
  final ClientStatus? clientStatus;
  final Object? error;

  const VpnState({
    this.proxyState = const ProxyStopped(),
    this.clashMode,
    this.groups,
    this.clientStatus,
    this.error,
  });

  VpnState copyWith({
    ProxyState? proxyState,
    Object? clashMode = _unset,
    Object? groups = _unset,
    Object? clientStatus = _unset,
    Object? error,
  }) { ... }
}
```

- 字段命名用 `proxyState`（`flutter_sing_box` 的类型叫 `ProxyState`，
  与 fff_vpn 的 `ProxyStatus` 只是名字不同）。
- `connectedStatusStream` 提供 `ClientStatus`（上下行速率、累计流量、连接数），
  用来承接 fff_vpn 中 `trafficStream` / `ClientTraffic` 的角色，字段名
  `clientStatus`。
- `copyWith` 使用哨兵 `_unset` 区分“未传”与“显式 null”。
- 当 `proxyState` 变为 `ProxyStopped` 时，清空 `clashMode` 与 `groups`
  （照 fff_vpn 的语义，避免停止后残留旧会话的组信息）。`clientStatus` 不清空。
- `VpnState` 不实现 `Equatable`，与 `fff_vpn` 的 `VpnState` 保持一致。
  后续常驻状态类按 fff_vpn 风格实现 `Equatable`。

#### 错误语义

- `ProxyStopped.errMessage` 非空 → `error = errMessage`（原始字符串）。
  这是相对 fff_vpn（`Exception(errMessage)`）的**刻意差异**：现有 UI 直接展示
  `errMessage`，包一层会让文案变成 `Exception: xxx`，违反“行为不变”。
- 命令抛异常 → `_VpnErrorOccurred` → `error = e`（原始异常对象）。
- `error` 只在状态变化时由根级 `BlocListener` 消费；不清空历史错误的场景由
  `listenWhen` 的 `prev.error != curr.error` 控制。

### 4.4 get_it 装配

```dart
// lib/src/injection.dart
final sl = GetIt.instance;

void initDependencies() {
  sl.registerLazySingleton<FlutterSingBox>(() => FlutterSingBox());
  sl.registerLazySingleton<VpnBloc>(
    () => VpnBloc(singBox: sl<FlutterSingBox>()),
  );
}
```

- `main()` 中先 `initDependencies()`，再用 `sl<FlutterSingBox>().init()`
  完成内核初始化（保持 `runApp` 前完成）。
- 后续 slice 把 Storage / Service / 其他 Cubit 逐步注册进来。
- 单测优先通过构造函数注入假插件；确实依赖 `sl` 的测试在 `setUp` 里
  `await sl.reset()`，避免全局状态串扰。

### 4.5 根级接入

`main()`：

```dart
initDependencies();
await sl<FlutterSingBox>().init();

runApp(
  ProviderScope(
    child: MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) => sl<VpnBloc>()..add(const VpnInitRequested()),
        ),
      ],
      child: const MyApp(),
    ),
  ),
);
```

- `ProviderScope` 保留，未迁移的 Riverpod 代码继续工作。
- `BlocProvider` 挂在 `ProviderScope` 内、`MyApp` 外，页面通过
  `context.read<VpnBloc>()` / `BlocListener` 获取。

根级错误监听：

- 在 `MyApp.build` 中，用 `BlocListener<VpnBloc, VpnState>` 包住
  `MaterialApp.router`：

```dart
BlocListener<VpnBloc, VpnState>(
  listenWhen: (prev, curr) => prev.error != curr.error && curr.error != null,
  listener: (context, state) {
    AppLogger.e('Vpn Error: ${state.error}', error: state.error);
    SnackBarUtil.showError('${state.error}');
  },
  child: MaterialApp.router(...),
)
```

- 移除 `main_page.dart` 中现有的 `ref.listen(stateWrapperVMProvider, ...)`
  错误 SnackBar 逻辑，避免重复提示。
- 监听放在 `MyApp` 而不是 `MainPage`，与 fff_vpn 一致；同时覆盖
  splash / onboarding 等不在 shell 内的路由。

### 4.6 UI 接入范围

本 slice 只接两个点：

1. **异常停止 SnackBar**：根级 `BlocListener<VpnBloc>`（见 4.5）。
2. **Home 启停**：
   - `lib/src/ui/home/mobile/home_connect.dart`：
     `ref.read(flutterSingBoxProvider).startVpn()` → 
     `context.read<VpnBloc>().add(const VpnStartRequested())`；
     `stopVpn()` 同理。
   - `lib/src/ui/home/tv/home_page_tv.dart`：`_PowerButton._activate` 中
     权限检查后改发 `VpnStartRequested` / `VpnStopRequested`。
   - 状态展示仍读 `stateWrapperVMProvider`，本 slice 不迁移。

其余内核命令暂不迁移：

- `setClashMode`（`clash_mode_switch.dart`、settings mobile/tv）
- `selectOutbound` / `urlTest` / `setGroupExpand`（`group_vm.dart`、
  `proxies_page_vm.dart`）
- Windows 服务查询/安装（`windows_service_vm.dart`）

原因：这些命令与各自的状态消费方绑定，随对应 Cubit 迁移一起改，避免同一
组件内同时出现“命令走 Bloc、状态走 Riverpod”的混用。

### 4.7 测试

新增 `test/blocs/vpn/vpn_bloc_test.dart`：

- 假插件 `_FakeFlutterSingBox extends FlutterSingBox`：
  - 4 条流用 `StreamController.broadcast`，override 对应 getter；
  - 7 个命令 override 后记录调用（`startVpn` / `stopVpn` /
    `setClashMode` / `selectOutbound` / `setGroupExpand` / `urlTest` /
    `serviceReload`）；
  - 不触碰 `FlutterSingBoxPlatform.instance`。
- 用例：
  1. `VpnInitRequested` 后订阅 4 条流；流事件更新对应字段。
  2. `ProxyStopped(errMessage: ...)` → `state.error` 非空。
  3. `ProxyStopped` 时 `clashMode` / `groups` 被清空。
  4. 7 个命令事件分别调用插件对应方法。
  5. 命令抛异常 → `state.error` 被设置。
  6. 未 `VpnInitRequested` 就发命令 → 不调用插件、`state.error` 为未初始化错误。
  7. `close()` 后流不再推送状态（订阅已取消）。
- 测试中不使用全局 `sl`：`VpnBloc(singBox: fake)`。

调整现有测试：

- `test/ui/home/home_page_tv_test.dart`：
  - 把 `flutterSingBoxProvider.overrideWithValue(_RecordingSingBox)` 改为
    `BlocProvider.value(value: VpnBloc(singBox: _RecordingSingBox(calls)))`；
  - 测试前 `bloc.add(const VpnInitRequested())` 并 pump 完成初始化；
  - 断言仍为 `['check', 'startVpn']`（`VpnInitRequested` 不写入 `calls`）。
- `test/ui/main_page_err_snack_bar_test.dart`：
  - 现有语义是“状态变化触发 SnackBar、初始状态不触发、正常停止不触发”；
  - 改为测试根级监听组件：构造 `VpnBloc(singBox: fake)`，用
    `BlocProvider.value` + 生产同款 `BlocListener` 包一个 `MaterialApp`，
    通过 fake 的流控制器依次推送状态并断言 SnackBar 有无。
  - 若把根级 `BlocListener` 抽成公开 widget（见“实现者自由度”），直接测该 widget。
  - SnackBar 文案必须精确等于 `内核启动失败`（不带 `Exception: ` 前缀）。

### 4.8 验收

- `flutter pub get` 成功。
- `flutter analyze` 无新增告警。
- `flutter test` 全绿。
- Windows / Android 至少各手动冒烟一次：
  - Home 点击连接 → 状态进入 starting/started；
  - 点击停止 → stopped；
  - 构造一次异常停止（如断网/错误配置）→ 只弹一次错误 SnackBar；
  - 正常停止不弹。

## 5. 风险与应对

| 风险 | 应对 |
|------|------|
| Riverpod 与 Bloc 同时订阅内核流，状态不同步 | 两条订阅都来自同一 broadcast stream；命令统一经 VpnBloc 后不再有第二写入方 |
| `BlocProvider(create:)` 在 App 销毁时 close 单例 Bloc | 与 fff_vpn 相同；测试用 `BlocProvider.value` 并自行 close，避免重复 close |
| get_it 全局状态影响 widget 测试 | UI 只从 `context` 取 Bloc；单测构造函数注入；必要时 `sl.reset()` |
| `connectedStatusStream` 频率高，VpnState 频繁 emit | 本 slice 只有根级 listener 消费；`listenWhen` 过滤 error 变化。后续若页面对状态敏感，用 `BlocSelector` 或拆分流量状态 |
| Windows 未实现 `connectedStatusStream` | VpnBloc 容错订阅，捕获同步 `UnimplementedError` 并记日志；`clientStatus` 在 Windows 上保持 null |
| Windows `init()` 时序 | 保持 runApp 前初始化，VpnBloc 不接管 |
| 现有 TV/错误提示测试失效 | 按 4.7 改写，保持原有断言意图 |

## 6. 留给实现者的自由度

以下细节由实现者在编码/写计划时决定，不需要再次发起设计讨论：

- 根级错误监听是否抽成独立 widget（如 `VpnErrorListener`）以方便测试；
  若抽，放在 `lib/src/ui/widgets/` 或 `lib/src/blocs/vpn/` 均可。
- 假的 `FlutterSingBox` 与测试 harness 的组织方式。
- `vpn_bloc.dart` 内部私有方法的拆分与命名（`_onProxyStateUpdated` 等）。
- 测试中断言状态序列时使用 `emitsInOrder` 或逐个 `pump`，按可读性选择。
- `main.dart` 中 `ProviderScope` 与 `MultiBlocProvider` 的嵌套顺序
  （建议 `ProviderScope` 在外，保持现有 Riverpod 行为）。

## 7. 完成后的下一步

Slice 1 验收通过后，按 Phase 2 迁移内核派生链：

`StateWrapperCubit` → `GroupCubit` → `HomeProxiesCubit` / `ProxiesPageCubit`，
并删除 `sing_box_providers.dart` 中的 5 个 StreamProvider。该阶段开始前单独
出设计与计划。

## 8. Slice 1 实现记录

- 新增：`lib/src/injection.dart`、`lib/src/blocs/vpn/{vpn_bloc,vpn_event,vpn_state}.dart`、
  `lib/src/ui/widgets/vpn_error_listener.dart`。
- 接入：`main.dart` 的 get_it 装配与根级 `MultiBlocProvider` / `VpnErrorListener`；
  Home 手机/TV 的启停改发 Bloc 事件；`MainPage` 移除旧的 Riverpod 错误监听。
- 测试：新增 `test/blocs/vpn/vpn_bloc_test.dart`、
  `test/ui/widgets/vpn_error_listener_test.dart`、`test/helpers/fake_flutter_sing_box.dart`；
  改写 `test/ui/home/home_page_tv_test.dart`；删除 `test/ui/main_page_err_snack_bar_test.dart`。
- 验证：`flutter analyze` 无告警；本次相关测试 23 项全通过；完整测试 114 通过、
  1 项失败（`test/logo_render_test.dart` 的 golden 文件 `logo_flutter_golden.png`
  未入库，与本次改动无关）。
- 未执行设备/模拟器手动冒烟（Windows / Android），待验收时补。
