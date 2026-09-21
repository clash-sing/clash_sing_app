# mmkv 32 位 Android 双车道构建设计

- 日期：2026-09-22
- 状态：已确认（对话中逐项收敛）
- 涉及仓库：`clash_sing_app`、`flutter_sing_box`

## 背景与问题

- BA102 电视盒子是纯 32 位固件（`abilist64` 为空、`zygote32`），只能运行 armeabi-v7a 包；MMKV 官方版本线能力集不相交：**1.3.x**（1.3.7 起恢复 ARMv7）**无 Windows 实现**（桌面支持 2.2.3 才引入），**2.x**（2.0.0 起）**移除 32 位 Android 支持**（AAR 无 v7a `.so` + `MMKV.java` 的 `initialize()` 检查 `Process.is64Bit()` 抛 `UnsupportedArchitectureException`）。
- Dart 单版本规则下一个 pubspec 只能解析一个 mmkv 版本供全平台共享，pub 层面无两全版本。
- 关键不变量：**Dart 侧 mmkv 与原生 `com.tencent:mmkv` AAR 必须同版**。两侧 cbridge 签名跨大版本不兼容（`getMMKVWithID` 5 参 vs 12 参、`mmkvInitialize` 变体、`reKey`/`checkReSetCryptKey` 的 aes256 参数等），错配即启动崩溃。

## 决策：双车道

- **主干车道**（常态）：pubspec `mmkv: ^2.4.2`，产出 universal / arm64-v8a / x86_64 APK 与 Windows 安装包。存量 64 位用户原地不动，升级零数据格式交叉。
- **32 位车道**（CI 内临时翻转）：单独 job 把 pubspec 改为 `mmkv: ^1.3.17` 后构建 armeabi-v7a APK（车道每次构建取当时最新的 1.3.x——用户裁定的浮动约束，换取自动跟进 LTS 修复）。1.3.x × v7a 是官方推荐配对；32 位设备从未被服务过（旧 v7a 包在任何设备均启动即崩、未写过数据），无历史包袱。
- 版本覆盖原则：**每个 mmkv 版本只覆盖它不得不覆盖的人群**，避免全量切换造成存量用户 2.4.2→1.3.17 的跨版本数据迁移。

## 机制设计

### 单一事实源：pubspec.lock → AAR 同版

两个 gradle 文件的 mmkv 依赖版本不再手写，而是**从 `pubspec.lock` 读出实际解析的 mmkv 版本，AAR 使用同一版本号**（Dart `mmkv` 与 `com.tencent:mmkv` 锁步发版）：

```kotlin
// Dart 与原生 AAR 必须同版（cbridge 签名跨大版本不兼容），以 pubspec.lock 解析结果为单一事实源
fun mmkvVersion(): String {
    val lock = rootProject.file("../pubspec.lock")
    if (!lock.exists()) return "2.4.2" // 插件独立构建等无 lock 场景兜底
    return Regex("""name:\s*mmkv\s*\n(?:.*\n)*?\s*version:\s*"?(\d+\.\d+\.\d+)""")
        .find(lock.readText())?.groupValues?.get(1) ?: "2.4.2"
}
```

- 正则必须锚定整名 `mmkv` + 换行——lock 中存在 `mmkv_android` / `mmkv_ios` 等前缀撞名条目。
- 选择「解析版本」而非「位数（target-platform）」作为信号：致命不变量是版本一致而非位数；按位数判断会留下"构建了 32 位但忘了翻 pubspec"→ Dart 2.4.x + AAR 1.3.x 错配崩溃的 footgun，版本配对使错配在机制上不可能发生。
- `rootProject.file("../pubspec.lock")` 的解析场景：
  - app 构建时：rootProject = `clash_sing_app/android` → 读到 app 的 lock ✓
  - 插件被 app 依赖时：插件 android 模块挂进 app 的 gradle 构建，rootProject 同上 → 读到 app 的 lock ✓
  - 插件 example 独立构建：rootProject = `example/android` → 读到 example 的 lock ✓
  - 插件 android 模块独立跑单测（无 lock）：兜底 2.4.2 ✓

### 改动文件

| 仓库 | 文件 | 改动 |
|---|---|---|
| flutter_sing_box | `android/build.gradle.kts` | `implementation("com.tencent:mmkv:2.4.2")` → `${mmkvVersion()}` |
| flutter_sing_box | `pubspec.yaml` | mmkv 约束放宽 `^2.4.2` → `>=1.3.17 <3.0.0`；版本 bump 2.0.5 |
| flutter_sing_box | `README.md` | 说明上层应用可降级 mmkv 至 1.3.x（32 位 Android 场景），原生依赖自动配对 |
| clash_sing_app | `android/app/build.gradle.kts` | 同插件：依赖行换 `${mmkvVersion()}`（modules/replacedBy 块保持不变） |
| clash_sing_app | `pubspec.yaml` | `flutter_sing_box: ^2.0.4` → `^2.0.5`（mmkv 保持 `^2.4.2`） |
| clash_sing_app | `.github/workflows/release.yml` | 见下节 |
| clash_sing_app | `CLAUDE.md` / `android/CLAUDE.md` | 双车道机制、本地 32 位构建步骤说明 |

**插件约束放宽是「CI 只改 pubspec 一行」成立的前提**：否则插件的 `^2.4.2` 与 app 声明的 `1.3.17` 在 pub 解析时冲突，需要 `dependency_overrides` 硬压。放宽后两种声明均可直接解析（插件 Dart 代码对 1.3.17 / 2.4.x 双向兼容，两态均已编译验证过）。

## CI 设计（release.yml）

### 主干车道调整（build-android）

- universal 与 split 构建都加 `--target-platform android-arm64,android-x64`：
  - 剔除 v7a split（2.4.2 AAR 无 v7a `.so`，该产物在任何设备上启动即崩，属有害产物）；
  - universal 同步去掉 v7a 的 `libflutter.so`，32 位设备从"能安装但启动崩"变为"安装时即被 ABI 检查拒绝"，更安全；
  - 现状 2.4.2 AAR 本就无 v7a `.so`，universal 对 32 位设备本就不可用，无功能损失。
- **实证项**：`--split-per-abi` 与多值 `--target-platform` 的组合需实际验证；若不支持则回退为分 ABI 分别构建。

### 新增 build-android-32 job

- 复用 build-android 的环境/签名步骤，差异仅在构建前：
  1. `sed` 把 pubspec.yaml 的 `mmkv: ^2.4.2` 改为 `mmkv: ^1.3.17`；
  2. `flutter pub get` + build_runner（lock 重新解析为 1.3.17，gradle 自动配 1.3.17 AAR）；
  3. `flutter build apk --release --target-platform android-arm`；
  4. 上传独立 artifact（如 `app-release-apk-v7a`）。
- CI 工作区一次性，**无需还原**步骤。
- `workflow_dispatch` 手动验证链路时该 job 一并执行。

### release job 调整

- `needs` 加入 build-android-32；下载新 artifact 并重命名为 `ClashSing-Android-<tag>-armeabi-v7a.apk` 放入 `release-files/android/`；
- 现有 `release-files/android/*.apk` 的 Release 创建与外仓同步 glob 自动覆盖新产物，无需额外改动。

## 明确不做 / 已否决方案

| 方案 | 否决原因 |
|---|---|
| Windows 换文件后端（弃 MMKV） | 用户判断"不用 mmkv 代价太大"；桌面数据量小但失去统一格式与 mmap 可靠性 |
| 插件内自绑 Windows FFI 通道（core 2.4.2 + cbridge vendored） | 可行但需 ~200 行自维护绑定与原生构建，双车道方案使其失去必要性 |
| 自编「2.4.2 全 ABI」AAR | 2.4.2 × v7a 是官方从未测试的组合，长期自担验证责任；用户明确不做 |
| gradle 按位数（target-platform）条件依赖 | 位数不是致命不变量，版本才是；留错配 footgun |
| Android 全量切 1.3.x | 每个存量用户升级都变成 2.4.2→1.3.17 跨版本数据迁移，风险面不可接受 |
| 本地 32 位构建脚本（build_android_32.ps1） | YAGNI：gradle 自动配对后本地构建 = 翻 pubspec 一行 + pub get + build，文档说明即可 |

## 风险与验证清单

1. **CI 全链路**：workflow_dispatch 触发，确认三个构建 job 与产物齐全（含 v7a）。
2. **`--split-per-abi` × 多值 `--target-platform`**：实证组合可用性（见上）。
3. **BA102 盒子完整回归**：v7a 包的设置/订阅/TV 全流程，以及 v7a→v7a 的升级路径。
4. **arm64 包回归**：应与现状产物等价（除 universal/split 的 ABI 集合变化外无行为差异）。
5. **正则锚定**：用真实 pubspec.lock（含 mmkv_android/mmkv_ios 条目）验证只命中 mmkv 本体。
6. **边缘数据交叉**（一次性验证或文档注明）：64 位手机安装 v7a 包（1.3.17 写入）后换装 arm64/universal（2.4.2 读取）。MMKV 官方口径文件格式跨版本稳定。
7. **交付顺序**：插件（2.0.5，含约束放宽 + gradle 改造 + README）先行发布 → app 升级依赖并改 CI。CI 的 32 位车道依赖 pub.dev 上的 2.0.5 才能直接 sed pubspec 生效。

## 升级语义备忘

- 32 位设备永远只走 v7a 车道（1.3.17 线），升级路径 v7a→v7a 无格式交叉。
- 64 位设备永远走主干（2.4.x 线），存量用户升级零交叉。
- 全平台唯一交叉路径：64 位手机先装 v7a 包再换装 arm64/universal（罕见换装场景）。
