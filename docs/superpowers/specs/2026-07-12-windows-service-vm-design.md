# Windows 服务管理迁移到 VM 设计

日期：2026-07-12
分支：dev

## 背景

当前 Windows 系统服务（`clash_sing_service`）相关的 App 侧逻辑放在
`lib/src/common/windows_service_providers.dart`，包含：

- `windowsServiceStatusProvider`：手写 `FutureProvider<WindowsServiceStatus>`，非 Windows 平台短路返回 `unsupported`。
- `getWorkingDir()`：返回可执行文件同目录（helper.exe / sing-box.exe 所在路径），顶层函数，当前零引用。

消费端仅一处：`lib/src/ui/home/mobile/home_page_mobile.dart` 用 `ref.listen<AsyncValue<WindowsServiceStatus>>` 订阅，在状态为 `notInstalled` 时弹一次提示对话框。

## 目标

- 新增 Windows 系统服务**生命周期操作**（本轮：状态查询 + install；uninstall 等后续）。
- 让该逻辑符合项目"**common 放无状态 provider / vm 放有状态 ViewModel**"的既有分界：有状态、带操作方法的职责应放在 `src/vm/` 下、用 `@riverpod` 注解 class。

## 非目标（本轮不做）

- 不实现 `uninstall` / CLI 级 `start` / `stop`：插件层 `flutter_sing_box` 当前仅暴露 `queryServiceStatus()` 与 `installService(HelperConfig)`，缺这些方法；需后续跨工程补齐插件层后再做。
- 不动代理流量的启停（`startVpn` / `stopVpn` / `serviceReload`）——它们已跨平台统一在 `flutterSingBoxProvider` + `StateWrapperVM`，不属于"Windows 服务管理"范畴。
- 不改造 `sing_box_providers.dart`（其手写 provider 风格保持不变）。

## 设计

### 新文件：`lib/src/vm/windows_service_vm.dart`

```dart
@riverpod
class WindowsServiceVM extends _$WindowsServiceVM {
  @override
  Future<WindowsServiceStatus> build() async {
    if (!io.Platform.isWindows) return WindowsServiceStatus.unsupported;
    return _query();
  }

  Future<WindowsServiceStatus> _query() =>
      ref.read(flutterSingBoxProvider).queryServiceStatus();

  /// 主动刷新状态：重置为 loading 再查询。
  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_query);
  }

  /// 安装 Windows 系统服务。成功后刷新状态。
  Future<bool> install() async {
    final config = _buildHelperConfig();
    final ok = await ref.read(flutterSingBoxProvider).installService(config);
    if (ok) await refresh();
    return ok;
  }

  HelperConfig _buildHelperConfig() => HelperConfig(
        helperServiceName: windowsServiceName,
        helperServiceDisplayName: windowsServiceDisplayName,
        helperServiceDescription: windowsServiceDescription,
        singBoxExecute: p.join(_workingDir, 'sing-box.exe'),
        singBoxConfig: p.join(_workingDir, 'sing-box-config.json'),
        singBoxPort: 0,
      );
}

/// 可执行文件同目录（helper.exe / sing-box.exe 所在路径）。
String get _workingDir => io.Platform.isWindows
    ? p.dirname(io.Platform.resolvedExecutable)
    : '';
```

说明：
- `build()` 返回 `Future<WindowsServiceStatus>` → 生成的 `windowsServiceVMProvider` 暴露 `AsyncValue<WindowsServiceStatus>`，与现有消费端 `ref.listen<AsyncValue<WindowsServiceStatus>>` 签名一致。
- `getWorkingDir()` 迁移为本文件私有顶层常量 `_workingDir`（无外部引用，无需公开）。
- 常量 `windowsServiceName` / `windowsServiceDisplayName` / `windowsServiceDescription` 与类型 `HelperConfig` / `WindowsServiceStatus` 均由 `flutter_sing_box` 导出，import 即可。

### 删除：`lib/src/common/windows_service_providers.dart`

整体删除（内容全部迁入新 vm）。

### 消费端改动：`lib/src/ui/home/mobile/home_page_mobile.dart`

- import：`src/common/windows_service_providers.dart` → `src/vm/windows_service_vm.dart`。
- `windowsServiceStatusProvider` → `windowsServiceVMProvider`。
- `ref.listen` 的回调签名与逻辑不变（仍按 `AsyncValue<WindowsServiceStatus>` 处理）。

### 代码生成

新增 `part 'windows_service_vm.g.dart';`，需执行：

```bash
dart run build_runner build --delete-conflicting-outputs
```

## 影响面

- `windowsServiceStatusProvider` 仅 1 处引用（`home_page_mobile.dart`），迁移面极小。
- `getWorkingDir()` 零引用，迁移无外部影响。
- 不触碰任何跨平台代理启停链路。

## 风险

- 低。属同语义搬迁 + 新增一个 install 方法；插件层 `installService` 已存在并被验证。
- 注意 build_runner 必须跑，否则 `.g.dart` 缺失导致编译失败。
