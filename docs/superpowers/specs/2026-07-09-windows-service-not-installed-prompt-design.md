# Windows 服务未安装时弹出提示对话框

- 日期：2026-07-09
- 状态：已认可，待实现
- 涉及仓库：`clash_sing_app`（唯一改动）
- 关联：消费上一轮 spec「Windows 端启动时检测 `clash_sing_service` 安装状态」（2026-07-06，已实现 `windowsServiceStatusProvider`）

## 1. 背景与目标

上一轮 spec 已实现检测能力：`flutter_sing_box` 插件新增 `queryServiceStatus()`，App 层用 `windowsServiceStatusProvider`（`FutureProvider<WindowsServiceStatus>`）暴露状态。该轮明确把"UI 消费（提示弹窗等）"列为 **out of scope**。

[home_page_mobile.dart:29](../../../lib/src/ui/home/mobile/home_page_mobile.dart) 已 `ref.watch(windowsServiceStatusProvider)`，但未消费。

**本轮目标**：补一块最小化的 UI 消费——**当 Windows 服务未安装时弹出提示对话框**，用于验证"检测链路能否正确识别服务未安装"这一负面场景。这是一次验证性、临时性的实现；真正的安装/启动链路（`install`/`start`）另行实现，不在本轮。

## 2. 范围

**In scope（本轮做）**

- 在首页监听 `windowsServiceStatusProvider`，状态为 `notInstalled` 时弹出纯提示对话框。
- 本次 App 运行只弹一次。
- 三套 i18n（zh / en / zh-Hant）文案。

**Out of scope（本轮不做）**

- 任何"安装服务"动作（按钮、调用 `helper.exe install`、提权流程）。
- 对 `stopped` / `running` 之外的异常态（`error` / `unknown`）的 UI 提示。
- 持久化"不再提示"开关。
- macOS / Linux 的提示（provider 在非 Windows 返回 `unsupported`，天然不弹）。

## 3. 已定决策

| 决策点 | 结论 | 备注 |
|--------|------|------|
| 挂载点 | `home_page_mobile.dart` | Windows 首页实际渲染 `HomePageMobile`：`home_page.dart` 传入 `desktopUI: null`，`ResponsiveLayout` 对 `null` fallback 到 `mobileUI`，故任意窗口宽度都用 mobile 版 |
| 触发时机 | 进首页即检测（复用已有 `ref.watch` 的 lazy 触发） | 验证目的，触发时机不讲究 |
| 触发方式 | `ref.listen`（build 内注册） | FutureProvider 由 loading→data 的状态变化会触发一次回调，正好在检测完成时弹 |
| 弹出状态 | 仅 `notInstalled` | 其余状态见 §6 对照表 |
| 频率 | 本次运行只弹一次 | 文件级 top-level `bool` 控制，与 widget 生命周期解耦；冷启动重置 |
| 对话框动作 | 纯提示，单按钮"知道了"（复用 `S.of(context).ok`） | 无安装入口 |
| 正文 debug 信息 | 正文末尾附带实际 `status.name` | 为验证目的，便于一眼确认检测链路返回值 |
| i18n | 三套 ARB 均补 key；状态值在代码 append，ARB 不带占位符 | 保持文案纯净 |

## 4. 挂载点确认

[responsive_layout.dart](../../../lib/src/ui/widgets/responsive_layout.dart)：

```dart
return desktopUI ?? mobileUI;   // desktopUI 为 null → 走 mobileUI
```

[home_page.dart](../../../lib/src/ui/home/home_page.dart)：

```dart
return const ResponsiveLayout(mobileUI: HomePageMobile(), desktopUI: null);
```

结论：Windows 上（任意窗口宽度）首页都渲染 `HomePageMobile`。改 `home_page_mobile.dart` 是正确的唯一位置。

## 5. 设计

### 5.1 触发与监听

在 `_HomePageMobileState.build` 内，于现有 `ref.watch(windowsServiceStatusProvider)` 之后新增 `ref.listen`：

```dart
ref.listen<AsyncValue<WindowsServiceStatus>>(
  windowsServiceStatusProvider,
  (previous, next) {
    next.whenData((status) {
      if (!_windowsServicePromptShown &&
          status == WindowsServiceStatus.notInstalled) {
        _windowsServicePromptShown = true;
        if (!mounted) return;
        _showNotInstalledDialog(status);
      }
    });
  },
);
```

- `ref.listen` 仅在 provider 状态变化时触发：FutureProvider 首次 `loading → data` 即触发，恰为检测完成时。
- `whenData`：仅在 `data` 分支处理，`loading`/`error` 跳过。
- `mounted` 守卫：防止异步回调抵达时 widget 已卸载（虽 listen 随 build 生命周期，仍防御性检查）。

### 5.2 "只弹一次"载体

文件级 top-level 变量（`home_page_mobile.dart` 顶部、class 之外）：

```dart
/// 本次 App 运行是否已弹过"服务未安装"提示。
/// top-level 可变状态：与 widget 生命周期解耦，切 tab / rebuild / 热重载都不重弹；冷启动重置。
bool _windowsServicePromptShown = false;
```

> 选 top-level 而非实例字段：首页是 `StatefulShellRoute.indexedStack` 的一部分，实例 state 在 tab 间保留，但"本次运行只弹一次"语义更贴近进程级；top-level 最简单可靠。验证性代码可接受其"非纯函数"代价。

### 5.3 对话框

风格对齐 [add_rule_dialog.dart](../../../lib/src/ui/append_rules/mobile/add_rule_dialog.dart)（`AlertDialog` + `S.of(context)` + `TextButton`）：

```dart
void _showNotInstalledDialog(WindowsServiceStatus status) {
  showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(S.of(context).serviceNotInstalledTitle),
      content: Text(
        '${S.of(context).serviceNotInstalledMessage}\n'
        '检测状态：${status.name}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(S.of(context).ok),
        ),
      ],
    ),
  );
}
```

> `检测状态：${status.name}` 为验证用 debug 信息（仅 `notInstalled` 时进入此分支，故此处恒为 `notInstalled`，但保留 `status` 参数以备后续扩展到其他状态）。

### 5.4 i18n

`app_zh.arb`（模板）、`app_en.arb`、`app_zh_Hant.arb` 各新增：

| key | zh | en | zh-Hant |
|-----|----|----|---------|
| `serviceNotInstalledTitle` | 未检测到系统服务 | System service not detected | 未偵測到系統服務 |
| `serviceNotInstalledMessage` | 代理功能依赖的 clash_sing_service 尚未安装。 | The clash_sing_service that proxy depends on is not installed. | 代理功能依賴的 clash_sing_service 尚未安裝。 |

新增后执行 `flutter gen-l10n` 重新生成 `lib/generated/`。

`S.of(context).ok` 已存在，复用。

## 6. 状态语义对照（哪些弹 / 哪些不弹）

| `WindowsServiceStatus` | 含义 | 是否弹窗 |
|------------------------|------|---------|
| `notInstalled` | 服务未安装 | **弹** |
| `stopped` | 已安装未运行 | 不弹 |
| `running` | 运行中 | 不弹 |
| `unknown` | helper 返回 unknown / stdout 未识别 | 不弹（避免误报） |
| `error` | 调用异常 / 超时 / helper.exe 缺失 | 不弹（避免误报） |
| `unsupported` | 非 Windows | 不弹（provider 短路，listen 收到 `data(unsupported)` 但不匹配 `notInstalled`） |

## 7. 改动文件清单

| 文件 | 动作 | 改动 |
|------|------|------|
| `lib/src/ui/home/mobile/home_page_mobile.dart` | Modify | 顶部加 top-level `_windowsServicePromptShown`；import `WindowsServiceStatus`；build 内加 `ref.listen`；新增 `_showNotInstalledDialog` 方法 |
| `lib/l10n/app_zh.arb` | Modify | 新增 2 个 key |
| `lib/l10n/app_en.arb` | Modify | 新增 2 个 key |
| `lib/l10n/app_zh_Hant.arb` | Modify | 新增 2 个 key |
| `lib/generated/` | 生成 | `flutter gen-l10n`（不手改） |

## 8. 验证

**手动（Windows 实机）**

1. 服务未安装：管理员执行 `clash_sing_helper.exe uninstall`（或从未安装）→ 冷启动 App → 进首页 → 弹窗，正文末尾显示 `检测状态：notInstalled`。
2. 只弹一次：关掉弹窗 → 切到其他 tab 再回首页 → **不重复弹**。
3. 服务在：`clash_sing_helper.exe install`（自动 start）→ 冷启动 App → **不弹**。
4. 非 Windows：Android/iOS 上不弹（provider 返回 `unsupported`）。

> 注：本轮只验证检测链路的 UI 消费，不验证 install/start（其依赖的 `sing-box-config.json` 尚未生成，见上一轮 spec §7）。

## 9. 合规与跨仓库注意

- 本轮仅改 `clash_sing_app`（默认分支 `main`，当前工作分支 `dev`）。
- 编辑 `_HomePageMobileState` 前用 GitNexus MCP 跑 `impact({target: "_HomePageMobileState", direction: "upstream"})`，预期 LOW（仅 `ResponsiveLayout` / `HomePage` 持有）。
- 提交前跑 `detect_changes({scope: "compare", base_ref: "main"})`，确认受影响范围限于 `home_page_mobile.dart` + ARB + 生成文件。
- 不触碰 `flutter_sing_box`、`windows_helper_service`。

## 10. 验收标准

1. Windows + 服务未安装：进首页 5s 内弹出提示对话框，正文含 `notInstalled`。
2. 本次运行只弹一次（切 tab / rebuild 不重弹）。
3. 服务已安装（`stopped`/`running`）时不弹。
4. 非 Windows 平台不弹，且不调用 helper。
5. 对话框文案在 zh / en / zh-Hant 三语言下均正确。
6. `detect_changes` 无意外波及。
