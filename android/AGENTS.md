# AGENTS.md

This file provides guidance to AI coding agents (e.g. Claude Code) when working with code in this repository.

> 本目录是 Flutter 工程 `clash_sing_app` 的 **Android 平台目录**，不是独立仓库。`flutter` / `dart` 构建与测试命令一律在仓库根目录执行（见根目录 AGENTS.md）；本文件只补充 Android 平台特有的构建细节，避免在 Gradle 配置里踩坑。

## 构建配置速览

| 项 | 值 | 出处 |
|---|---|---|
| Gradle wrapper | 9.6.1 | `gradle/wrapper/gradle-wrapper.properties` |
| AGP | 9.3.1 | `settings.gradle.kts` |
| Kotlin | 2.4.20 | `settings.gradle.kts` |
| compileSdk / targetSdk | 37 | `app/build.gradle.kts` |
| minSdk | 26 | `app/build.gradle.kts` |
| Java / JVM target | 17 | `app/build.gradle.kts` |
| applicationId / namespace | `com.cs.clash_sing_app` | `app/build.gradle.kts` |

## 构建产物重定向

根级 `android/build.gradle.kts`（非 `app/` 下那份）把 rootProject 的 buildDirectory 指到 `../../build`，子项目再各自落到 `build/<子项目名>`。因此 Gradle 产物（含 APK）全部在**仓库根**的 `build/` 下（如 `build/app/outputs/apk/...`），不存在 `android/app/build/`——排查产物或手动清缓存时别找错目录；`flutter clean` 清的正是仓库根 `build/`。

由于外部插件子项目在版本升级或切换 `dependency_overrides` 路径后仍复用同一个 `build/<子项目名>` 目录，Gradle 对 Kotlin 源码按相对源目录判定增量时容易复用 KGP 按旧路径索引的 `caches-jvm`，导致同模块未改动文件中的符号报 `Unresolved reference`。为此 `android/build.gradle.kts` 在 `subprojects` 中将每个子项目的 `projectDir` 路径（`subprojectDirPath`）注册为 Kotlin 编译任务的输入属性，路径不变时保持增量、路径变化时自动触发该子项目非增量全量重编并重建 `caches-jvm`。

## 原生代码

`app/src/main/kotlin/com/cs/clash_sing_app/` 里承担跨层职责的有：

- **MyApplication**：`onCreate()` 里调用 `MMKV.initialize(this)`——MMKV 原生初始化发生在 Flutter 引擎启动之前，Dart 侧 `mmkv` 插件随后复用同一默认 rootDir（Flutter 侧存储封装见根 AGENTS.md 的 `src/storage/`）。
- **SubscriptionUpdateJob**：界面进程不在、VPN 连着时更新到期的订阅。JobScheduler 到点后在单独的 `:update` 进程里起一个没有界面的 Flutter 引擎，入口是 `lib/src/common/background_subscription_update.dart` 的 `backgroundSubscriptionUpdate`，做完就结束进程。它只写好新内容和生效配置，不让内核重载：重载要先关隧道，这时流量走直连，用户又不在看。打开 App 或回到前台时才重载一次，用上新内容（`catchUpWithBackground`，它也让界面重新读后台写过的数据库）。系统报告内存紧张（`MemoryInfo.lowMemory`）时这次不更新，30 分钟后再试：起引擎会再占几十 MB，系统可能因此结束内核进程、断开 VPN。时间由 Dart 侧在离开前台时排，在后台每次更新以后再排；MainActivity 到前台时取消任务，不强制结束正在跑的 `:update` 进程：它收到 `stop` 后中断下载，写完手上的内容、关好数据库、回报 `finish`，进程才结束；界面启动、回到前台后的自动更新都等它退出（`waitForUpdateToStop`，最多 10 秒）以后才读写数据库，两个进程不同时写；用户刚回来就手动更新的不等。进程仍可能被系统直接结束，所以：生效配置先写临时文件再改名；选中订阅的新内容写进数据库之前记下 `backgroundUpdateUnapplied`，内核重载以后清掉。
- **MainActivity**：注册 MethodChannel `com.cs.clash_sing_app_channel`（Dart 侧常量在 `lib/src/constants/app_constants.dart`），提供 `getLauncherApps` / `getAllApps` / `getAppIcon` / `isTv` / `stableDensity` / `canInstallApk` / `openInstallSettings` / `installApk` 八个方法。前三个是枚举已安装应用、取应用图标的原生实现，其中 `getLauncherApps` 和 `getAppIcon` 供分应用代理（split_tunneling）页面用，消费方为 `lib/src/blocs/split_tunneling/split_tunneling_cubit.dart`；`isTv` 供 `lib/src/tv/tv_detect.dart` 做设备形态探测，原生侧按 `uiMode == TELEVISION || hasSystemFeature(leanback)` 双重判定。`stableDensity` 返回这台设备出厂时的像素比（不随系统「显示大小」设置变），供 `lib/src/theme/stable_density.dart` 在启动时查一次，等比放大据此算比例。`getAllApps` 去掉 App 自己和声明了权限但没有 INTERNET 的应用（没有声明任何权限的保留），Dart 侧目前没有调用；`getAppIcon` 把图标转成 PNG bytes 回传。后三个供 App 内更新（`lib/src/common/app_updater.dart`）打开系统的安装界面。注意 pubspec 里另有 `installed_apps` 插件——两条应用枚举路径并存，改分应用代理相关功能时先确认走的是哪条。

## 签名（本地与 CI 两条路径）

`app/build.gradle.kts` 从 `android/local.properties` 读取 `keyAlias` / `keyPassword` / `storePassword`，keystore 固定为 `app/release.keystore`（已被 `.gitignore` 忽略，不入库）：

- **本地构建**：把 keystore 放到 `app/release.keystore`，并在 `android/local.properties` 写入上述三个键。
- **CI 构建**：release workflow 从 GitHub secrets 注入（机制见根 AGENTS.md「发布」）。

## mmkv 依赖替换规则（升级必看）

Flutter `mmkv` 插件的原生侧依赖 `com.tencent:mmkv`，`app/build.gradle.kts` 用 Gradle module replacement 把 `mmkv-static` / `mmkv-shared` 统一替换为 `com.tencent:mmkv`。版本号**不再手工维护**：构建时 `mmkvVersion()` 从 `pubspec.lock` 读取实际解析的 mmkv 版本并配对同版 AAR（Dart 与原生 cbridge 签名跨大版本不兼容，必须同版），升级 pubspec 的 mmkv 后 `flutter pub get` 即自动同步。排查用：`cd android && ./gradlew -q :app:printMmkvVersion`。

**32 位 Android（armeabi-v7a）车道**：pubspec 临时改为 `mmkv: ^1.3.17`（或经 `dependency_overrides` 压制）+ `flutter pub get` 后构建即可，原生侧自动配对同版 AAR（车道每次构建取当时最新的 1.3.x）；CI 侧见 release.yml 的 build-android-32 job，机制设计见 `docs/superpowers/specs/2026-09-22-mmkv-32bit-android-dual-lane-design.md`。

## R8 与 ABI splits

- release 构建：`isMinifyEnabled` + `isShrinkResources`，keep 规则在 `app/proguard-rules.pro`（Flutter、MMKV、coroutines）。
- ABI splits 的 include 列表按 `target-platform` gradle 属性动态圈定（主干车道不含 armeabi-v7a；直接 gradlew 缺省为 Flutter 支持的三个 ABI）；同一份列表（`targetAbis`）也用于 `packaging.jniLibs.excludes`，把列表外 ABI 的 `.so` 排除出 universal 包（这条打包规则对 APK 和 AAB 都生效）——插件 AAR 自带各 ABI 的 `.so`，不排除的话 universal 包会带着没有 libflutter.so 的半套 ABI。因此主干车道的 universal 包只含 arm64-v8a、x86_64，只支持 32 位 ARM 的设备装它会报 `INSTALL_FAILED_NO_MATCHING_ABIS`，这类设备用 armeabi-v7a 包。
- ABI splits：`armeabi-v7a` / `arm64-v8a` / `x86_64` + universal APK，产物名 `ClashSing-<versionName>`（`base.archivesName`），对应根 AGENTS.md 的 `flutter build apk --split-per-abi`。
- 启用 coreLibraryDesugaring（`desugar_jdk_libs` 2.1.5）。
- 原生库压缩存放（`packaging.jniLibs.useLegacyPackaging = true`）：APK 从 GitHub Release 直接下载，AGP 默认的不压缩存放会让 `.so`（主要是 libbox.so）撑大下载的包；压缩后下载的包小很多，代价是安装时系统把 `.so` 解出到应用的 `lib/` 目录，按 ABI 分的包装好后的总占用比改前多出大约压缩后的 `.so` 那么大，因为解出的一份抵掉了改前 APK 里不压缩的那份（TV 盒子同样如此）；universal 包只解出设备所用的一种 ABI，其余 ABI 的 `.so` 也变成压缩存放，装好后的总占用反而变小。具体大小随 libbox 版本变化。是否生效以构建产物为准：`unzip -v <APK>` 列出的 `lib/` 下所有 `.so` 条目，压缩方式（Method 列）都以 `Defl` 开头（如 `Defl:N`）即为生效，不压缩存放时为 `Stored`。

## Manifest 说明

- VPN Service 相关权限/服务声明**不在本 manifest**，由 `flutter_sing_box` 插件的 manifest 在构建时合并进来——找 VPN 入口要去插件工程，别在这里加。
- `QUERY_ALL_PACKAGES` + `<queries>` launcher 过滤：为分应用代理枚举已安装应用（`installed_apps` 插件与 MainActivity 自有 channel 都依赖它，见「原生代码」）。
- `ACCESS_LOCAL_NETWORK`（Android 17 本地网络保护）：目标版本 37 的应用缺少该权限时，自己的套接字不能访问本机网卡所在网段，走 `direct` 的局域网地址（路由器后台、NAS 等）与局域网节点都会 TCP 握手超时且无报错。清单声明只是前提，运行时还必须申请：申请入口在 `lib/src/utils/local_network_permission.dart`，连接前与通知权限一起触发（手机与 TV 两条连接入口都接）；用户拒绝只影响局域网访问，不影响其余联网。
- `REQUEST_INSTALL_PACKAGES` 与 `FileProvider`（authority 为 `${applicationId}.update`，只共享缓存目录的 `update/`，见 `res/xml/update_paths.xml`）：App 内更新用，把下载的安装包交给系统安装。Android 11 上，用户打开「安装未知应用」开关时系统会结束 App 的全部进程，VPN 也会断开；安装包留在缓存里，重新打开后再点「更新」不会重新下载。
- `TransportBackendDiscovery` 服务上的 `backend:…CctBackendFactory` meta-data 用 `tools:node="remove"` 去掉：扫码（mobile_scanner → bundled ML Kit）带进来的 datatransport 会经这个 CCT 后端把使用统计发到 firebaselogging.googleapis.com，去掉注册后新产生的统计不再发出，识别不受影响。ML Kit 经 Google Play 服务记的接口调用事件不走这条路径，manifest 去不掉。这段声明依赖扫码库，去掉或更换扫码依赖时一并处理；守护测试在 `test/common/android_manifest_test.dart`（只看源 manifest，合并结果以构建产物 `build/app/intermediates/merged_manifests/` 为准）。

## 不要动的东西

- `gradle.properties` 的 `android.builtInKotlin=false` / `android.newDsl=false` 是 Flutter migrator 自动写入的兼容开关。
- `gradle.properties` 的 `-Xmx8G` 等大堆参数为构建性能调优（已入库）；本机内存不足可临时调低，勿提交。
- `settings.gradle.kts` 从 `local.properties` 读 `flutter.sdk` 并 `includeBuild` Flutter Gradle 插件——直接跑 `gradlew` 前需确保该文件存在（正常由 Flutter 工具链维护）。
- `gradlew` / `gradlew.bat` / `gradle-wrapper.jar` 被 `.gitignore` 忽略（新版 Flutter 模板做法，由 Flutter 工具链按需注入）：fresh clone 后这些文件可能不存在，直接 `./gradlew` 会失败，需先跑一次 `flutter build` / `flutter run` 补齐。
