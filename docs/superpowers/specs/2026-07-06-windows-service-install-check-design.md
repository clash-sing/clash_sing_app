# Windows 端启动时检测 `clash_sing_service` 安装状态

- 日期：2026-07-06
- 状态：已认可，待实现
- 涉及仓库：`flutter_sing_box`（主改动）、`clash_sing_app`（消费）
- 相关程序：`windows_helper_service`（产物 `clash_sing_helper.exe`，仅作为被调用方，本设计不改它）

## 1. 背景与目标

桌面平台（Windows）没有 Android VPN Service，sing-box 内核改由独立的系统服务助手 `clash_sing_helper.exe` 以系统服务方式托管。该 helper 随 `flutter_sing_box` 插件打包在 `assets/windows/clash_sing_helper.exe`。

App 在 Windows 端启动后，需要先知道 `clash_sing_service` 这个系统服务**是否已经安装**，以便上层（UI 或后续的安装/启动流程）据此决策。

**目标**：提供"检测 `clash_sing_service` 安装/运行状态"的能力，并通过 Riverpod provider 暴露给上层。

## 2. 范围

**In scope（本轮做）**

- 在 `flutter_sing_box` 插件新增 Windows 平台的 `queryServiceStatus()` 能力。
- 插件 `init()` 增补释放 `clash_sing_helper.exe`。
- 插件层幂等生成 `helper.json`（`clash_sing_helper.exe status` 的前置依赖）。
- 在 `clash_sing_app` 新增 `windowsServiceStatusProvider` 暴露状态。

**Out of scope（本轮不做）**

- 未安装时自动安装、已安装未运行时自动启动（自愈链路）。
- 任何 UI 消费（状态页、提示弹窗等）。
- macOS / Linux 的对等实现（接口预留，本轮仅 Windows 实现真正生效）。
- 修改 `windows_helper_service`（Go 工程）。

## 3. 已定决策

| 决策点 | 结论 | 备注 |
|--------|------|------|
| 检测手段 | 调用 `clash_sing_helper.exe status`，解析 stdout | README 约定的官方只读查询入口，普通权限 |
| helper.json 前置 | 检测前由插件幂等生成 helper.json | status 内部 `mustReadConfig` 强依赖该文件，缺失会 panic |
| 代码归属 | 检测逻辑下沉到 `flutter_sing_box` 插件 | 平台差异由插件吸收，App 调统一 API |
| 范围 | 仅检测 + 暴露状态，不自动安装/启动 | |
| helper 工作目录 | 方案 B：`clash_sing_helper.exe` 与 `helper.json` 落在 `dirname(Platform.resolvedExecutable)`（exe 同目录），与 sing-box.exe 一致 | 见 §9 已知风险 |
| config 字段路径 | helper.json 的 `config` 字段指向 exe 同目录下的 `sing-box-config.json` | CheckAndSet 只校验绝对路径、不校验文件存在，故 status 现在即可跑 |
| 常量归属 | 服务名等常量定义在**插件层**并 export，App 复用 | 单一真相源 |
| unsupported 表达 | `WindowsServiceStatus` 枚举新增 `unsupported` 成员 | 非 Windows 平台返回它 |

## 4. 架构

```
clash_sing_app (App)                        flutter_sing_box (插件)
┌───────────────────────┐                   ┌─────────────────────────────────┐
│ windowsServiceStatus  │  watch/refresh    │ FlutterSingBox (门面)            │
│ Provider (FutureProv) │ ────────────────▶ │   queryServiceStatus()           │
└───────────────────────┘                   │            │                    │
                                            │            ▼                    │
                                            │ FlutterSingBoxPlatform (抽象)    │
                                            │            │                    │
                                            │            ▼ (仅 Windows)        │
                                            │ FlutterSingBoxWindows            │
                                            │   1. 释放 clash_sing_helper.exe  │
                                            │   2. 幂等生成 helper.json        │
                                            │   3. Process.run ... status      │
                                            │   4. 解析 stdout → 枚举          │
                                            └────────────┬────────────────────┘
                                                         ▼
                                          clash_sing_helper.exe status
                                                         │
                                                         ▼
                                          Windows SCM (查询 clash_sing_service)
```

## 5. 插件层改动（`flutter_sing_box`，默认分支 `master`）

### 5.1 新增枚举 `WindowsServiceStatus`

新增文件 `lib/src/constants/windows_service_status.dart` 定义该枚举，并在 `lib/src/constants/index.dart` 中导出。成员：

- `notInstalled` —— 服务未安装
- `stopped` —— 服务已安装但未运行
- `running` —— 服务运行中
- `unknown` —— helper 返回 `unknown`，或 stdout 未识别
- `error` —— 调用异常 / 超时 / helper.exe 缺失 / helper.json 生成失败
- `unsupported` —— 当前平台不是 Windows（无该概念）

需要一个 `WindowsServiceStatus fromHelperOutput(String raw)` 工厂，把 `clash_sing_helper.exe status` 的 stdout（trim 后）映射到枚举：`running/stopped/notInstalled/unknown/error` 直连，其余未识别值 → `unknown`。

### 5.2 常量迁入插件层

将下列常量定义在插件层（`lib/src/constants/`）并经 `flutter_sing_box.dart` 导出：

- `windowsServiceName = 'clash_sing_service'`
- `windowsServiceDisplayName = 'Clash Sing Service'`
- `windowsServiceDescription = 'Clash Sing Service helps to launch Clash Sing core'`

App 侧 `lib/src/constants/app_constants.dart` 中现有的这三个常量**删除**，改为从插件 import 复用（确保所有引用点同步更新）。

### 5.3 `FlutterSingBoxPlatform`（抽象接口）

新增方法（默认抛 `UnimplementedError`）：

```dart
Future<WindowsServiceStatus> queryServiceStatus() {
  throw UnimplementedError('queryServiceStatus() has not been implemented.');
}
```

### 5.4 `FlutterSingBoxWindows`（Windows 平台实现）

**`init()` 增补**：在现有释放 `sing-box.exe` / `libcronet.dll` 之后，增加释放 `clash_sing_helper.exe`：

- asset 路径：`packages/flutter_sing_box/assets/windows/clash_sing_helper.exe`
- 目标目录：`p.dirname(io.Platform.resolvedExecutable)`（与现有两个产物一致）
- 失败处理：与 sing-box.exe 一致——`copyAssetToDirectory` 返回 `false` 时抛 `Exception('复制 clash_sing_helper.exe 资源失败')`。helper.exe 是检测的必需依赖，失败应向上抛，使 `queryServiceStatus` 捕获后返回 `error`。

**新增 `queryServiceStatus()` 实现**：

1. `ensureHelperJson()`：在工作目录（exe 同目录）幂等生成 `helper.json`。
   - 已存在 → 不覆盖（保护服务运行时回写的 `port` 字段）。
   - 不存在 → 写入（字段见 §7）。
   - 生成失败（IO 异常等）→ 让异常向上抛，由 `queryServiceStatus` 捕获并返回 `error`。
2. `Process.run(helperExePath, ['status'])`，设 5 秒超时。
3. 取 `result.stdout.toString().trim()`，用 `WindowsServiceStatus.fromHelperOutput` 映射。
4. try-catch 包裹：任何异常（含超时、ProcessException）→ `error`。

helper.exe 绝对路径 = `p.join(p.dirname(io.Platform.resolvedExecutable), 'clash_sing_helper.exe')`。

### 5.5 `FlutterSingBox`（门面）

新增转发方法：

```dart
Future<WindowsServiceStatus> queryServiceStatus() {
  return FlutterSingBoxPlatform.instance.queryServiceStatus();
}
```

## 6. App 层改动（`clash_sing_app`，默认分支 `main`）

新增 `lib/src/common/windows_service_providers.dart`：

```dart
final windowsServiceStatusProvider =
    FutureProvider<WindowsServiceStatus>((ref) async {
  if (!io.Platform.isWindows) return WindowsServiceStatus.unsupported;
  return ref.watch(flutterSingBoxProvider).queryServiceStatus();
});
```

特性：

- 非 Windows 短路返回 `unsupported`，不触碰插件。
- lazy：首次被 watch 时触发检测。
- 选用 `FutureProvider`（非 autoDispose）：首次检测后状态常驻，多处 watch 共享同一次 helper 调用结果，避免反复拉起 `clash_sing_helper.exe`。
- `ref.refresh(windowsServiceStatusProvider)` 可手动重测。
- 本轮无 UI 消费，仅提供能力。

`app_constants.dart` 删除三个迁入插件的常量，更新所有引用点改从插件 import。

## 7. helper.json 字段与生成规则

落盘路径：`p.join(p.dirname(io.Platform.resolvedExecutable), 'helper.json')`（与 helper.exe 同目录，满足 `windows_helper_service/interval/config.go` 的 `getConfigPath`）。

字段：

| 字段 | 值 | 来源 |
|------|----|------|
| `helperName` | `'clash_sing_service'` | `windowsServiceName`（插件层） |
| `helperDisplayName` | `'Clash Sing Service'` | `windowsServiceDisplayName`（插件层） |
| `helperDescription` | `'Clash Sing Service helps to launch Clash Sing core'` | `windowsServiceDescription`（插件层） |
| `execute` | sing-box.exe 绝对路径（exe 同目录） | `p.join(exeDir, 'sing-box.exe')` |
| `config` | exe 同目录下 `sing-box-config.json` 绝对路径 | `p.join(exeDir, 'sing-box-config.json')`（文件可不存在） |
| `port` | `0` | 运行时由服务回写，初始 0 |

生成幂等性：已存在则**不覆盖**；不存在才写。理由：服务运行后会向 `helper.json` 回写实际监听端口，覆盖会丢失该信息。

> 注：`config` 字段当前指向的文件本轮并不生成（Windows 端 sing-box 配置生成不在范围内）。`CheckAndSet`（`interval/config.go`）只校验该字段为非空绝对路径，**不校验文件是否存在**，故 `status` 命令现在即可正常执行并返回 `notInstalled` 等结果。未来真正生成 sing-box 配置时写到该路径即可，helper.json 无需改动。

## 8. 错误处理矩阵

| 情况 | 返回 |
|------|------|
| 非 Windows 平台 | `unsupported` |
| `Process.run` 超时（>5s） | `error` |
| `Process.run` 抛异常 / helper.exe 不存在 | `error` |
| helper.json 生成失败 | `error` |
| stdout = `running` / `stopped` / `notInstalled` / `unknown` / `error` | 对应枚举直连 |
| stdout 为其他未识别值 | `unknown` |

## 9. 已知风险

**方案 B 固有：release 时 helper.json 写入权限。** `helper.json` 与 `clash_sing_helper.exe` 同落在 exe 同目录。release 安装到 `Program Files` 时，普通用户对该目录只读，生成 `helper.json` 会失败 → 检测返回 `error`。缓解策略（不在本轮实现，仅记录）：

- 打包时安装到 per-user 可写目录（如 `%LOCALAPPDATA%\<AppName>`），或
- 接受"首次需提权生成 helper.json"（与未来的 install 流程合并）。

debug 构建不受影响（exe 在可写的 build 目录）。

## 10. 测试策略

**单元测试（插件层）**

- mock `Process.run`，覆盖 stdout 五种值 → 枚举映射正确。
- 超时 / ProcessException → `error`。
- `ensureHelperJson` 幂等：存在不覆盖、不存在则写入且字段正确。

**手动测试（Windows 实机）**

- 服务未安装 → `notInstalled`。
- 服务已安装未运行 → `stopped`。
- 服务已安装运行中 → `running`。

**非 Windows**

- 在 Android/iOS 上 `windowsServiceStatusProvider` 首次 watch 返回 `unsupported`，不触发插件调用。

## 11. 合规与跨仓库注意

- 本设计主改动在 `flutter_sing_box` 仓库，**默认分支是 `master`**（不是 main）。编辑任何 symbol 前在该仓库跑 `impact({target, direction:"upstream"})`；提交前 `detect_changes({scope:"compare", base_ref:"master"})`。
- `clash_sing_app` 端改动（provider、常量迁移）默认分支 `main`，对应回归对比用 `base_ref:"main"`。
- `windows_helper_service` 本轮不改，但其产物 `clash_sing_helper.exe` 的行为契约（status 返回值、helper.json 校验）是本设计的依赖前提。

## 12. 验收标准

1. Windows 上首次 watch `windowsServiceStatusProvider`，能在 5s 内返回与真实服务状态一致的 `WindowsServiceStatus`。
2. 服务未安装时稳定返回 `notInstalled`（不报错、不 panic）。
3. 重复 watch / refresh 不覆盖服务回写的 `helper.json` port 字段。
4. 非 Windows 平台返回 `unsupported`，且不调用 `clash_sing_helper.exe`。
5. helper.exe 缺失或调用异常时返回 `error`，不使 App 崩溃。
6. `flutter_sing_box` 与 `clash_sing_app` 两仓库均通过 `detect_changes` 与回归对比。
