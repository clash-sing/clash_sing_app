# Windows CompanyName 改名：com.cs → com.clashsing

- 日期：2026-07-20
- 状态：已批准（方案 B，不兼容老版本）
- 关联文件：`windows/runner/Runner.rc`、`setup.iss`

## 背景与动机

`windows/runner/Runner.rc` 的 `CompanyName=com.cs` 经 `path_provider` 的 Windows 实现映射为运行时目录 `%LocalAppData%\com.cs\clash_sing_app`（`CompanyName` + `ProductName` 两层）。`com.cs` 形似占位符，规范化为 `com.clashsing`。

路径映射链路（仅作背景，本次不改）：

1. `flutter_sing_box` 的 `ProfileStorage.getStorageDirectory()` 在 Windows 调 `getApplicationCacheDirectory()`
2. `path_provider_windows` 从当前 exe 的 `VS_VERSION_INFO` 读取 `CompanyName` / `ProductName`，返回 `%LOCALAPPDATA%\{CompanyName}\{ProductName}`
3. 资产释放与 MMKV 落盘都基于此目录

## 决策

- **目标值**：`com.clashsing`（保留 `com.<标识>` 两段结构，符合反向域名规范）
- **兼容策略**：**不兼容老版本** —— 不写 MMKV 迁移逻辑、不处理老服务冲突、`setup.iss` 不保留对 `com.cs` 的清理
- **方案**：B（最小改名）

## 改动范围

### 1. `windows/runner/Runner.rc`

| 行 | 字段 | 改动 |
|----|------|------|
| 92 | `CompanyName` | `"com.cs"` → `"com.clashsing"`（**核心**，path_provider 据此生成新目录） |
| 96 | `LegalCopyright` 文本 | `com.cs` → `com.clashsing`（版权声明与 CompanyName 保持一致） |

### 2. `setup.iss`

| 行 | 内容 | 改动 |
|----|------|------|
| 12 | `#define MyAppPublisher` | `"com.cs"` → `"com.clashsing"`（连带 L26 `VersionInfoCompany` 自动跟着变） |
| 55 | 注释 `%LocalAppData%\com.cs\...` | `com.cs` → `com.clashsing` |
| 92 | 卸载清理目标 `...\AppData\Local\com.cs` | `com.cs` → `com.clashsing`（**单纯替换**，不保留双清理） |
| 18 | `AppId={{ACFC5703-...}}` | ⚠️ **保持不变**（升级识别 key，改了会装出两份） |

## 不在范围

- 其他平台的 `com.cs`：Android `applicationId` / iOS·macOS `PRODUCT_BUNDLE_IDENTIFIER` / method channel 名 —— 各自独立
- MMKV 数据迁移逻辑、老 `clash_sing_service` 卸载逻辑 —— 因「不兼容」策略不做

## 运行时效果

新版 App 首次启动将 `sing-box.exe` / `libcronet.dll` / `clash_sing_helper.exe` 释放到新目录 `%LocalAppData%\com.clashsing\clash_sing_app\`，MMKV 写到其下 `mmkv\`。本机若残留老 `com.cs` 目录或老服务，按不兼容策略不做处理（需开发者手动清理）。

## 验证

1. `flutter build windows --release`
2. 检查产物 exe 版本信息 `CompanyName = com.clashsing`
3. 运行，确认 `%LocalAppData%\com.clashsing\clash_sing_app\` 生成且三个二进制就位
4. `ISCC setup.iss` 编译安装包
5. 安装 → 卸载，确认卸载清理命中新目录

## 风险

- 不兼容策略下，本机老 `com.cs` 目录与老 `clash_sing_service` 不会自动清理；开发者在首次验证前需手动清掉（删目录 + `sc stop/delete clash_sing_service`）。
- `LegalCopyright` 改动仅为文本一致性，无运行时影响。
