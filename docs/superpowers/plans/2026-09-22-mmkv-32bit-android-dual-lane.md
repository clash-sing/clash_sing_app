# mmkv 32 位 Android 双车道构建设计 — 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 主干常态 mmkv 2.4.x，CI 独立 32 位车道临时降级 mmkv 1.3.17 构建 armeabi-v7a APK；gradle 侧从 pubspec.lock 自动配对同版原生 AAR。

**Architecture:** 双车道构建。pubspec.lock 是单一事实源：app 与插件两处 android 构建脚本读取实际解析的 mmkv 版本，为 `com.tencent:mmkv` AAR 配对同版本号（Dart 与原生 cbridge 签名跨大版本不兼容，必须同版）。app 的 ABI splits 改为按 `target-platform` 动态圈定，主干车道不再产出 v7a 分包。

**Tech Stack:** Flutter / Gradle Kotlin DSL / GitHub Actions / pub.dev（插件 OIDC 发布）

**Spec:** `docs/superpowers/specs/2026-09-22-mmkv-32bit-android-dual-lane-design.md`

## Global Constraints

- Dart `mmkv` 与 `com.tencent:mmkv` AAR **必须同版**（cbridge 签名跨大版本不兼容，错配即启动崩溃）。
- 主干 pubspec：`mmkv: ^2.4.2`；32 位车道：`mmkv: ^1.3.17`（CI sed 临时翻转，不还原——工作区一次性；车道每次构建取当时最新 1.3.x，用户裁定采用浮动约束）。
- 插件 `flutter_sing_box` 版本 bump 到 **2.0.5**，mmkv 约束放宽为 `>=1.3.17 <3.0.0`（这是「CI 只改 pubspec 一行」成立的前提）。
- ABI splits 动态化缺省值 `android-arm,android-arm64,android-x64`（直接跑 gradlew 保持旧行为）。
- 代码注释与 Git commit 消息用简体中文。
- app 仓库 commit 前按项目规约跑 GitNexus `detect_changes`（本计划改的是 gradle/yaml/md，预期报告为空或仅文档项）。
- 提交前 `dependency_overrides`（flutter_sing_box path 联调开关）必须注释还原——**Task 6 之前的本地验证依赖它保持启用态，Task 6 才注释**。
- 两个仓库各自独立 git：`d:\projs_dg\flutter_sing_box`（插件，先做）与 `d:\projs_dg\clash_sing_app`（后做）。

---

### Task 1: 插件 gradle — mmkv 版本自动配对

**Files:**
- Modify: `d:\projs_dg\flutter_sing_box\android\build.gradle.kts`

**Interfaces:**
- Produces: 顶层函数 `mmkvVersion(): String`（读 `rootProject.file("../pubspec.lock")`，返回 mmkv 语义化版本字符串；无 lock 或未命中兜底 `"2.4.2"`）；gradle 任务 `printMmkvVersion`（打印 `mmkv(AAR) = <version>`）。Task 4 在 app 侧复刻同一实现。

- [ ] **Step 1: 在 `dependencies` 块之前（`kotlin { }` 块之后）插入函数与验证任务，并替换依赖行**

在 `android/build.gradle.kts` 的 `dependencies {`（当前第 70 行）之前插入：

```kotlin
// mmkv Dart 包与原生 com.tencent:mmkv AAR 必须同版（cbridge 签名跨大版本不兼容），
// 以 pubspec.lock 实际解析的 mmkv 版本为单一事实源自动配对；
// 无 lock 场景（本模块脱离宿主 app 独立构建）兜底主干版本。
// 注意正则须锚定整名 mmkv + 换行：lock 中存在 mmkv_android / mmkv_ios 等前缀撞名条目。
fun mmkvVersion(): String {
    val lock = rootProject.file("../pubspec.lock")
    if (!lock.exists()) return "2.4.2"
    return Regex("""name:\s*mmkv\s*\n(?:.*\n)*?\s*version:\s*"?(\d+\.\d+\.\d+)""")
        .find(lock.readText().replace("\r\n", "\n"))?.groupValues?.get(1) ?: "2.4.2"
}

// 排查/验证用：./gradlew -q printMmkvVersion（宿主 app 构建时为 :flutter_sing_box:printMmkvVersion）
tasks.register("printMmkvVersion") {
    doLast { println("mmkv(AAR) = ${mmkvVersion()}") }
}
```

`dependencies` 块中的 `implementation("com.tencent:mmkv:2.4.2")` 改为：

```kotlin
    implementation("com.tencent:mmkv:${mmkvVersion()}")
```

- [ ] **Step 2: 经 example app 验证主干版本读取**

插件 android 目录无 gradlew，经 example 触发（example 的 rootProject 是 `example/android`，`../pubspec.lock` 正确指向 example 的 lock）：

```bash
cd /d/projs_dg/flutter_sing_box/example
flutter pub get
cd android && ./gradlew -q :flutter_sing_box:printMmkvVersion
```

Expected: 输出 `mmkv(AAR) = 2.4.2`（example lock 解析的是 mmkv 2.4.2）。
若任务路径报错，先 `./gradlew -q projects` 确认插件模块的工程路径名。

- [ ] **Step 3: 演练 32 位车道的版本翻转**

在 `example/pubspec.yaml` 末尾追加（若已有 `dependency_overrides:` 顶层键，则把 `mmkv: 1.3.17` 加到该键下）：

```yaml
dependency_overrides:
  mmkv: 1.3.17
```

```bash
cd /d/projs_dg/flutter_sing_box/example
flutter pub get
cd android && ./gradlew -q :flutter_sing_box:printMmkvVersion
```

Expected: 输出 `mmkv(AAR) = 1.3.17`（证明从 lock 读取、非硬编码）。

- [ ] **Step 4: 还原并复查**

```bash
cd /d/projs_dg/flutter_sing_box
git checkout -- example/pubspec.yaml example/pubspec.lock
cd example && flutter pub get && cd android && ./gradlew -q :flutter_sing_box:printMmkvVersion
```

Expected: 回到 `mmkv(AAR) = 2.4.2`。

- [ ] **Step 5: Commit（插件仓库）**

```bash
cd /d/projs_dg/flutter_sing_box
git add android/build.gradle.kts
git commit -m "feat(android): mmkv 原生依赖版本改为随 pubspec.lock 自动配对

Dart 与原生 cbridge 签名跨大版本不兼容，必须同版；从 pubspec.lock 读取
实际解析的 mmkv 版本作为单一事实源，消除手工同步版本的错配风险。
附 printMmkvVersion 任务用于排查验证。"
```

---

### Task 2: 插件 pubspec 约束放宽 + 版本 2.0.5 + README/CHANGELOG

**Files:**
- Modify: `d:\projs_dg\flutter_sing_box\pubspec.yaml:3`（version）、`:15`（mmkv 约束）
- Modify: `d:\projs_dg\flutter_sing_box\README.md`（Windows Notes 章节后新增小节）
- Modify: `d:\projs_dg\flutter_sing_box\CHANGELOG.md`（新增 2.0.5 段落；若文件不存在则按 ci.yml 约定创建，`## <版本>` 为段落标题）

**Interfaces:**
- Produces: 插件 2.0.5，mmkv 约束 `>=1.3.17 <3.0.0`——Task 5 的 CI sed 与 Task 4 的本地翻转依赖此约束（否则 1.3.17 与 `^2.4.2` 解析冲突）。

- [ ] **Step 1: 修改 pubspec.yaml**

`version: 2.0.4` → `version: 2.0.5`；`  mmkv: ^2.4.2` → `  mmkv: ">=1.3.17 <3.0.0"`。

- [ ] **Step 2: 验证插件解析与静态检查**

```bash
cd /d/projs_dg/flutter_sing_box
flutter pub get
flutter analyze --fatal-infos
```

Expected: pub get 成功且 lock 中 mmkv 仍解析为 2.4.2（宽约束下取最新兼容版）；analyze 无告警（与 CI 同参数）。

- [ ] **Step 3: README 增补小节**

在 `### Windows Notes` 小节之后、`### Migrating to 2.0.0` 之前插入：

````markdown
### Android 32-bit (armeabi-v7a) Builds

MMKV 2.x 不再支持 32 位 Android。若你的应用需要发布 armeabi-v7a 包（如 32 位 Android TV 盒子），可将 `mmkv` 依赖降级到 1.3.x——本插件对 mmkv 的约束已放宽（`>=1.3.17 <3.0.0`），且原生侧会从 `pubspec.lock` 读取实际解析的 mmkv 版本、自动配对同版 `com.tencent:mmkv` AAR，无需在 Gradle 里手工同步版本：

```yaml
dependencies:
  mmkv: 1.3.17   # 32 位 Android 车道；64 位车道保持 ^2.4.x
```

注意：Dart 侧 mmkv 与原生 AAR 必须同版（两者 cbridge 签名跨大版本不兼容），自动配对机制保证了这一点——请勿在应用 Gradle 里另行手写 mmkv 版本覆盖它。
````

- [ ] **Step 4: CHANGELOG 增补 2.0.5 段落**

按文件现有格式（新版在前）在顶部添加：

```markdown
## 2.0.5

- 放宽 mmkv 版本约束至 `>=1.3.17 <3.0.0`：上层应用可为 32 位 Android（armeabi-v7a）把 mmkv 降级到 1.3.x。
- Android 原生依赖改为从 `pubspec.lock` 自动配对与 Dart 侧同版的 `com.tencent:mmkv`，消除手工同步版本的错配风险。
```

- [ ] **Step 5: Commit（插件仓库）**

```bash
cd /d/projs_dg/flutter_sing_box
git add pubspec.yaml pubspec.lock README.md CHANGELOG.md
git commit -m "feat: 放宽 mmkv 约束支持上层降级至 1.3.x（32 位 Android）

约束放宽为 >=1.3.17 <3.0.0 并 bump 2.0.5；README 说明降级用法与
原生 AAR 自动配对机制。"
```

---

### Task 3: 发布插件 2.0.5（用户门禁 — 外发动作，须确认后执行）

**Files:** 无代码改动；推送 develop 与 tag `v2.0.5`（tag 触发 `.github/workflows/ci.yml`：build → OIDC publish → 从 CHANGELOG 提取 Release Notes 建 Release）。

- [ ] **Step 1: 与用户确认发布**（插件将出现在 pub.dev，外部可见）

- [ ] **Step 2: 推送并打 tag**

```bash
cd /d/projs_dg/flutter_sing_box
git push origin develop
git tag v2.0.5
git push origin v2.0.5
```

- [ ] **Step 3: 验证发布完成**

```bash
gh run watch --repo clash-sing/flutter_sing_box   # 等 build/publish/release 三 job 全绿
curl -s https://pub.dev/api/packages/flutter_sing_box | grep -o '"latest":{"version":"[^"]*"'
```

Expected: pub.dev latest = 2.0.5。

---

### Task 4: app gradle — 版本配对复刻 + ABI splits 动态化

**Files:**
- Modify: `d:\projs_dg\clash_sing_app\android\app\build.gradle.kts`（第 60-67 splits 块、第 69-80 dependencies 块）
- Modify: `d:\projs_dg\clash_sing_app\android\CLAUDE.md`（「mmkv 依赖替换规则」章节重写、「R8 与 ABI splits」补一行）

**Interfaces:**
- Consumes: Task 1/2 后的插件源码（经 app 当前**启用态**的 `dependency_overrides` path 依赖生效，验证无需等插件发布）。
- Produces: 与插件相同的 `mmkvVersion()` + `printMmkvVersion`（工程路径 `:app:printMmkvVersion`）；splits 按 `target-platform` 动态圈定（Task 5 的 CI 参数依赖此行为）。

- [ ] **Step 1: `android {` 块之前插入函数与任务（复刻 Task 1 的实现）**

```kotlin
// mmkv Dart 包与原生 com.tencent:mmkv AAR 必须同版（cbridge 签名跨大版本不兼容），
// 以 pubspec.lock 实际解析的 mmkv 版本为单一事实源自动配对。
// 注意正则须锚定整名 mmkv + 换行：lock 中存在 mmkv_android / mmkv_ios 等前缀撞名条目。
fun mmkvVersion(): String {
    val lock = rootProject.file("../pubspec.lock")
    if (!lock.exists()) return "2.4.2"
    return Regex("""name:\s*mmkv\s*\n(?:.*\n)*?\s*version:\s*"?(\d+\.\d+\.\d+)""")
        .find(lock.readText().replace("\r\n", "\n"))?.groupValues?.get(1) ?: "2.4.2"
}

// 排查/验证用：cd android && ./gradlew -q :app:printMmkvVersion
tasks.register("printMmkvVersion") {
    doLast { println("mmkv(AAR) = ${mmkvVersion()}") }
}
```

- [ ] **Step 2: 依赖行替换**

android{} 内嵌的 `dependencies` 块中 `implementation("com.tencent:mmkv:2.4.2")` 改为 `implementation("com.tencent:mmkv:${mmkvVersion()}")`（`modules { replacedBy }` 块原样保留）。

- [ ] **Step 3: splits 块动态化（替换现有 60-67 行）**

```kotlin
    splits {
        abi {
            isEnable = true
            reset()
            // 按本次构建的 target-platform 动态圈定 ABI（静态 include 会无视 flutter 的
            // --target-platform 限制，导致主干车道仍产出启动即崩的 v7a 分包）：
            // 主干车道传 android-arm64,android-x64 → 不出 v7a；32 位车道传 android-arm → 只出 v7a。
            // 直接跑 gradlew 时缺省全 ABI，保持旧行为。
            val targetPlatforms =
                (project.findProperty("target-platform") as? String)
                    ?: "android-arm,android-arm64,android-x64"
            val abis = targetPlatforms.split(",").mapNotNull { p ->
                when (p.trim()) {
                    "android-arm" -> "armeabi-v7a"
                    "android-arm64" -> "arm64-v8a"
                    "android-x64" -> "x86_64"
                    else -> null
                }
            }
            include(*abis.toTypedArray())
            isUniversalApk = true
        }
    }
```

- [ ] **Step 4: 验证主干读取（path override 启用态，插件源码即 Task 1/2 后状态）**

```bash
cd /d/projs_dg/clash_sing_app
flutter pub get
cd android && ./gradlew -q :app:printMmkvVersion && ./gradlew -q :flutter_sing_box:printMmkvVersion
```

Expected: 两行均输出 `mmkv(AAR) = 2.4.2`（app 模块与插件模块都从 app 的 lock 读到 2.4.2）。

- [ ] **Step 5: 全链车道演练（本地验证 32 位翻转）**

在 app `pubspec.yaml` 的 `dependency_overrides:` 段（当前含 flutter_sing_box path）下加一行 `  mmkv: 1.3.17`，然后：

```bash
cd /d/projs_dg/clash_sing_app
flutter pub get
cd android && ./gradlew -q :app:printMmkvVersion && ./gradlew -q :flutter_sing_box:printMmkvVersion
```

Expected: 两行均输出 `mmkv(AAR) = 1.3.17`。

保持此状态执行 debug 构建实证（验证 splits 动态化 + v7a 包内含 1.3.17 原生库）：

```bash
cd /d/projs_dg/clash_sing_app
flutter build apk --debug --target-platform android-arm
ls build/app/outputs/flutter-apk/
unzip -l build/app/outputs/flutter-apk/app-release.apk | grep "lib/armeabi-v7a/"
```

Expected: flutter-apk 目录得到单 APK（名称可能为 `app-release.apk` 或带 `ClashSing-<版本>` 前缀）；`lib/armeabi-v7a/` 列表含 `libmmkv.so`（1.3.17 AAR 提供）。

再验证主干车道排除 v7a：

```bash
flutter build apk --debug --split-per-abi --target-platform android-arm64,android-x64
ls build/app/outputs/flutter-apk/ | grep armeabi || echo "无 v7a 分包 ✓"
```

Expected: 输出「无 v7a 分包 ✓」。

- [ ] **Step 6: 还原演练状态**

```bash
cd /d/projs_dg/clash_sing_app
git checkout -- pubspec.yaml pubspec.lock macos/Flutter/GeneratedPluginRegistrant.swift windows/flutter/generated_plugin_registrant.cc windows/flutter/generated_plugins.cmake 2>/dev/null
flutter pub get
git status
```

Expected: 工作区仅剩本任务的 gradle/CLAUDE.md 改动。

- [ ] **Step 7: 更新 android/CLAUDE.md**

「## mmkv 依赖替换规则（升级必看）」整节替换为：

```markdown
## mmkv 依赖替换规则（升级必看）

Flutter `mmkv` 插件的原生侧依赖 `com.tencent:mmkv`，`app/build.gradle.kts` 用 Gradle module replacement 把 `mmkv-static` / `mmkv-shared` 统一替换为 `com.tencent:mmkv`。版本号**不再手工维护**：构建时 `mmkvVersion()` 从 `pubspec.lock` 读取实际解析的 mmkv 版本并配对同版 AAR（Dart 与原生 cbridge 签名跨大版本不兼容，必须同版），升级 pubspec 的 mmkv 后 `flutter pub get` 即自动同步。排查用：`cd android && ./gradlew -q :app:printMmkvVersion`。

**32 位 Android（armeabi-v7a）车道**：pubspec 临时改为 `mmkv: 1.3.17`（或经 `dependency_overrides` 压制）+ `flutter pub get` 后构建即可，原生侧自动配 1.3.17 AAR；CI 侧见 release.yml 的 build-android-32 job，机制设计见 `docs/superpowers/specs/2026-09-22-mmkv-32bit-android-dual-lane-design.md`。
```

「## R8 与 ABI splits」第一条 bullet 后补一行：

```markdown
- ABI splits 的 include 列表按 `target-platform` gradle 属性动态圈定（主干车道不含 armeabi-v7a；直接 gradlew 缺省全 ABI）。
```

- [ ] **Step 8: detect_changes + Commit（app 仓库）**

运行 GitNexus `detect_changes({scope: "unstaged"})`：预期仅 `android/app/build.gradle.kts`、`android/CLAUDE.md`，且无符号/执行流影响（gradle/md 不在索引内）。

```bash
cd /d/projs_dg/clash_sing_app
git add android/app/build.gradle.kts android/CLAUDE.md
git commit -m "feat(android): mmkv 原生依赖随 pubspec.lock 自动配对 + ABI splits 动态化

- mmkvVersion() 读 lock 为 AAR 配同版依赖（Dart/原生 cbridge 必须同版）
- splits 按 target-platform 圈定 ABI，主干车道不再产出 v7a 分包"
```

---

### Task 5: release.yml 双车道改造

**Files:**
- Modify: `d:\projs_dg\clash_sing_app\.github\workflows\release.yml`（build-android 两步、新增 job、release job）
- Modify: `d:\projs_dg\clash_sing_app\CLAUDE.md`（「发布」章节）

**Interfaces:**
- Consumes: Task 3 发布的插件 2.0.5（sed 后 pub 解析依赖其宽约束）；Task 4 的动态 splits。
- Produces: CI 产物 `app-release-apk-v7a`（内含 1 个 v7a APK）；发布产物 `ClashSing-Android-<tag>-armeabi-v7a.apk`（被现有 `release-files/android/*.apk` glob 自动带入 Release 与外仓同步）。

- [ ] **Step 1: build-android 两步构建限定 64 位**

「Build Universal APK」：`flutter build apk --release` → `flutter build apk --release --target-platform android-arm64,android-x64`
「Build Split APKs」：`flutter build apk --release --split-per-abi` → `flutter build apk --release --split-per-abi --target-platform android-arm64,android-x64`

- [ ] **Step 2: 新增 build-android-32 job（插在 build-android 与 build-windows 之间）**

```yaml
  build-android-32:
    name: Build Android 32-bit APK (armeabi-v7a)
    runs-on: ubuntu-latest
    env:
      SIGNING_SECRET: ${{ secrets.KEYSTORE_BASE64 }}
      KEY_ALIAS: ${{ secrets.KEY_ALIAS }}
      KEY_PASSWORD: ${{ secrets.KEY_PASSWORD }}
      STORE_PASSWORD: ${{ secrets.STORE_PASSWORD }}
    steps:
      - uses: actions/checkout@v6

      - name: Setup Java
        uses: actions/setup-java@v5
        with:
          distribution: 'zulu'
          # 与 build-android 保持一致：AGP 9.x lint 需 Java 21
          java-version: '21'

      - name: Setup Flutter
        uses: subosito/flutter-action@v2
        with:
          channel: 'stable'
          cache: true

      # 32 位车道：临时把 mmkv 降级到 1.3.x（MMKV 2.x 不支持 32 位 Android）。
      # flutter_sing_box >=2.0.5 的 mmkv 约束已放宽为 >=1.3.17 <3.0.0，
      # 因此 sed 这一行即可解析；gradle 侧自动配对同版原生 AAR（mmkvVersion）。
      # CI 工作区一次性，无需还原。
      - name: Downgrade mmkv for 32-bit lane
        # 注意 run 值必须整体加引号：sed 表达式含「冒号+空格」，作为 plain scalar 会被 YAML 拒绝
        run: "sed -i 's/^  mmkv: .*/  mmkv: ^1.3.17/' pubspec.yaml"

      - name: Get Dependencies
        run: flutter pub get

      - name: Run Build Runner
        # 注：新版 build_runner 默认删除冲突输出，旧参数 --delete-conflicting-outputs 已被移除
        run: dart run build_runner build

      - name: Setup Keystore
        if: ${{ env.SIGNING_SECRET != '' }}
        run: |
          echo "${{ env.SIGNING_SECRET }}" | base64 --decode > android/app/release.keystore
          echo "keyAlias=${{ env.KEY_ALIAS }}" > android/local.properties
          echo "keyPassword=${{ env.KEY_PASSWORD }}" >> android/local.properties
          echo "storePassword=${{ env.STORE_PASSWORD }}" >> android/local.properties

      - name: Verify Signing Secrets
        if: ${{ env.SIGNING_SECRET == '' }}
        run: |
          echo "::error::KEYSTORE_BASE64 等签名 secrets 未配置，无法进行发布构建（见 android/CLAUDE.md「签名」一节）。"
          exit 1

      - name: Build 32-bit APK
        if: ${{ env.SIGNING_SECRET != '' }}
        run: flutter build apk --release --target-platform android-arm

      - name: Upload 32-bit APK Artifact
        uses: actions/upload-artifact@v7
        with:
          name: app-release-apk-v7a
          path: build/app/outputs/flutter-apk/*.apk
```

- [ ] **Step 3: release job 接入新产物**

`needs: [build-android, build-windows]` → `needs: [build-android, build-windows, build-android-32]`。

在「Rename and Organize APKs」步骤之后、「Rename Windows Installer」之前插入：

```yaml
      - name: Download 32-bit APK
        uses: actions/download-artifact@v8
        with:
          name: app-release-apk-v7a
          path: release-files/android-v7a

      - name: Rename 32-bit APK
        # 单目标平台构建只产一个 APK（文件名随 archivesName 变化），取目录内唯一 apk 统一命名；
        # 落位后即被 Create Release 与外仓同步的 release-files/android/*.apk glob 覆盖
        run: |
          src=$(ls release-files/android-v7a/*.apk | head -n 1)
          if [ -z "$src" ]; then
            echo "::error::未找到 32 位 APK 产物"
            exit 1
          fi
          mv "$src" "release-files/android/ClashSing-Android-${{ github.ref_name }}-armeabi-v7a.apk"
          ls -lh release-files/android
```

- [ ] **Step 4: 更新 app CLAUDE.md「发布」章节**

build-android 条目改为「build-android（ubuntu）：build_runner → 从 secrets 注入签名 → 构建 universal + split-per-abi APK（`--target-platform android-arm64,android-x64`，均 64 位 ABI）」，其后新增条目：

```markdown
- **build-android-32**（ubuntu）：32 位车道——sed 把 pubspec 的 mmkv 临时降为 1.3.17 后构建 armeabi-v7a APK（`ClashSing-Android-<tag>-armeabi-v7a.apk`）。gradle 侧从 pubspec.lock 自动配对同版原生 AAR（android/CLAUDE.md「mmkv 依赖替换规则」）；机制设计见 `docs/superpowers/specs/2026-09-22-mmkv-32bit-android-dual-lane-design.md`。
```

- [ ] **Step 5: 本地实证 split × 多值 target-platform 组合（spec 验证项 2）**

```bash
cd /d/projs_dg/clash_sing_app
flutter build apk --debug --split-per-abi --target-platform android-arm64,android-x64
ls build/app/outputs/flutter-apk/
```

Expected: 仅 arm64-v8a / x86_64 分包与 universal，无 armeabi-v7a。若 flutter 不支持该组合（构建报错），回退方案：release.yml 中 split 步骤改为分别执行 `--target-platform android-arm64` 与 `--target-platform android-x64` 两次构建（Step 1 相应调整），并在本步骤记录实证结论。

- [ ] **Step 6: detect_changes + Commit（app 仓库）**

`detect_changes({scope: "unstaged"})`：预期仅 release.yml 与 CLAUDE.md。

```bash
cd /d/projs_dg/clash_sing_app
git add .github/workflows/release.yml CLAUDE.md
git commit -m "ci(release): 新增 32 位 Android 构建车道，主干限定 64 位 ABI

- build-android 两个构建步骤加 --target-platform android-arm64,android-x64，
  不再产出（任何设备上启动即崩的）v7a 分包
- 新增 build-android-32 job：pubspec 临时降级 mmkv 1.3.17 构建 v7a 包，
  release job 汇总为 ClashSing-Android-<tag>-armeabi-v7a.apk"
```

---

### Task 6: app pubspec 升级插件依赖 + override 还原

**Files:**
- Modify: `d:\projs_dg\clash_sing_app\pubspec.yaml:45`（flutter_sing_box 版本）、`:48-50`（dependency_overrides 注释还原）

**Interfaces:**
- Consumes: Task 3 已发布的插件 2.0.5（pub 解析 hosted 版本）。
- Produces: 干净的主干依赖态（CI 构建即此状态）。

- [ ] **Step 1: 修改 pubspec.yaml**

`  flutter_sing_box: ^2.0.4` → `  flutter_sing_box: ^2.0.5`；`dependency_overrides:` 段注释还原为：

```yaml
# dependency_overrides:
#   flutter_sing_box:
#     path: ../flutter_sing_box
```

- [ ] **Step 2: pub get 并验证 lock**

```bash
cd /d/projs_dg/clash_sing_app
flutter pub get
grep -A7 "^  mmkv:" pubspec.lock
grep -A7 "^  flutter_sing_box:" pubspec.lock
grep -c "mmkv_win32" pubspec.lock
```

Expected: mmkv 块 `version: "2.4.2"`；flutter_sing_box 块为 `source: hosted` + `version: "2.0.5"`；`mmkv_win32` 条目存在（计数 ≥ 1，Windows 实现随 2.4.x 回归）。

- [ ] **Step 3: 回归 analyze + 全量测试**

```bash
flutter analyze
flutter test
```

Expected: 均通过（依赖切换不应影响任何行为）。

- [ ] **Step 4: detect_changes + Commit（app 仓库）**

`detect_changes({scope: "unstaged"})`：预期仅 pubspec.yaml / pubspec.lock / 各平台 generated registrant。

```bash
cd /d/projs_dg/clash_sing_app
git add pubspec.yaml pubspec.lock macos/Flutter/GeneratedPluginRegistrant.swift windows/flutter/generated_plugin_registrant.cc windows/flutter/generated_plugins.cmake
git commit -m "chore(deps): 升级 flutter_sing_box 至 ^2.0.5 并还原本地联调 override

2.0.5 放宽 mmkv 约束至 >=1.3.17 <3.0.0，支撑 32 位 Android 车道降级"
```

---

### Task 7: 端到端验证（用户门禁 — 推送与真机操作）

**Files:** 无代码改动。

- [ ] **Step 1: 与用户确认推送 develop 并触发链路验证**

```bash
cd /d/projs_dg/clash_sing_app
git push origin develop
gh workflow run release.yml --ref develop    # workflow_dispatch 零副作用验证（release job 自动跳过）
gh run watch --repo clash-sing/clash_sing_app
```

Expected: build-android（universal/arm64/x64）、build-android-32（v7a）、build-windows 全绿；release job 被条件跳过。

- [ ] **Step 2: 检查产物**

从 Actions run 页面下载 `app-release-apk-v7a` artifact，确认单 APK 且 `unzip -l` 显示 `lib/armeabi-v7a/libmmkv.so` 存在；`app-release-apks` 中无 armeabi-v7a 文件。

- [ ] **Step 3: BA102 盒子回归（手动清单，参考 docs/superpowers/tv-verify-checklist.md）**

无线 adb 安装 v7a APK（盒子纯 USB Host，见既知约束常需 `-s` 指定），逐项验证：启动不崩（MMKV 初始化过位数守卫）→ 设置读写（主题/语言切换后重启保留）→ 订阅导入与切换 → TV D-pad 焦点全流程 → 代理启停。首次安装即新数据，无升级迁移路径需要验证。

- [ ] **Step 4: 记录验证结论**（如发现问题回到对应 Task 修复重走）

---

## Self-Review 记录

- Spec 覆盖：机制设计（Task 1/4）、插件放宽与发布（Task 2/3）、CI 双车道（Task 5）、主干回正（Task 6）、验证清单 1-7（Task 5 Step 5、Task 7、Task 4 Step 5）、交付顺序插件先行（Task 顺序）——均有对应任务。Spec 的「本地脚本」在明确不做清单中，无任务 ✓。
- 类型一致性：`mmkvVersion()`/`printMmkvVersion` 两处实现逐字一致；artifact 名 `app-release-apk-v7a` 在 Task 5 产生/消费一致。
- 无占位符：所有代码块完整可粘贴；实证项带回退方案。
