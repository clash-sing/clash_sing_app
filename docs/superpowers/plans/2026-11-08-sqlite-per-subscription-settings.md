# 结构化数据迁移 SQLite + 按订阅个性化设置 实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 个性化设置（UA / 测速 URL / 跳过证书校验 / 附加规则）改为「全局默认 + 按订阅覆盖」，结构化数据（订阅 / 规则 / 选中态）从 MMKV 迁入 app 层 drift/SQLite，插件存储职责收缩为路径契约 + 交接通道。

**Architecture:** 两阶段交付——Part A（`../flutter_sing_box`）精简 `ProfileStorage` 为 `CoreStorage`、`ProfileService` 拆为纯下载解析并发布 4.0.0；Part B（本仓库）建 drift 三表 + Repository + 一次性迁移 + Bloc/UI 切换。`cs_profile` MMKV 收缩为 Dart↔原生交接通道（`using_config` + `selected_profile_name` 两键），Android 原生零 SQLite 依赖、无 UI 启动能力保留。

**Tech Stack:** drift + drift_dev + sqlite3_flutter_libs（Android/Windows）；flutter_bloc + get_it（既有）；MMKV 保留承载全局偏好。

**Spec:** `docs/superpowers/specs/2026-11-08-sqlite-per-subscription-settings-design.md`（本计划从 spec 出发，执行者须同时阅读 spec）

## Global Constraints

- 两仓库根：app = `/Users/haonet/projs_dg/clash_sing_app`，插件 = `/Users/haonet/projs_dg/flutter_sing_box`；任务标题标明所属仓库。
- 插件静态分析必须 `flutter analyze --fatal-infos` 零告警；app 用 `flutter analyze`（flutter_lints 6）。
- 代码注释与 commit 消息用简体中文。
- GitNexus 工作区规则（两仓库均已索引）：改符号前跑 `impact`，提交前跑 `detect_changes`。
- `using_config.json` 文件机制、存储根目录选择（Android=文档目录 / Windows=缓存目录）、`profiles/profile_<id>.json` 命名——全部不动。
- MMKV 实例名 `app-settings` / `cs_settings` / `cs_profile` 不变；`append-rule` 实例读后废弃不删。
- l10n：模板 `lib/l10n/app_zh.arb`，改 ARB 后必须 `flutter gen-l10n`；`S.of(context)` 非空。
- app 的 `dependency_overrides`：Task B1 启用（path: ../flutter_sing_box），Task B14 注释还原并 `flutter pub get` 验证——提交发版前绝不能处于启用态（`check_release_ready.sh` 会拦截）。
- 插件版本 3.1.0 → 4.0.0（breaking）；app 依赖 `flutter_sing_box: ^3.1.0` → `^4.0.0`（B14）。
- 修改 freezed/@JsonSerializable/build_runner 相关文件后必须 `dart run build_runner build`。

## Review Focus

1. **升级用户规则/订阅丢失**：v1 迁移幂等（重复执行不重复插入、不覆盖新数据）、`last_run_version` 门槛冻结后未来版本不重跑 → Task B5 测试。
2. **删除订阅后残留**：级联清规则（CASCADE）、选中态置空并顺延（SET NULL + 事务顺延）→ Task B2/B3 测试。
3. **规则合并顺序错误**：订阅规则必须排在全局规则之前、层内按 position → Task B8 测试。
4. **无 UI 启动断链**：`selected_profile_name` 未写时原生 `stopAndAlert(EmptyConfiguration)` 直接停服 → Task B5（迁移末尾写）+ B8（merge 末尾写）+ 手动验证项（B13）。
5. **allowInsecure 跨订阅泄漏**：A 订阅的宽松证书设置不得影响 B 订阅下载（每次下载前按 resolve 值设置；注意 DioClient 现有 `kDebugMode ||` 恒放行仅限 debug）→ Task B9 测试。

---

# Part A：flutter_sing_box（插件精简，先行完成并合入 develop）

### Task 1 (A1): `ProfileStorage` 精简并改名 `CoreStorage`

**Files:**
- Modify: `lib/src/storage/profile_storage.dart` → 改名 `lib/src/storage/core_storage.dart`
- Modify: `lib/flutter_sing_box.dart` 及 `lib/src/storage/index.dart`（barrel 导出更名）
- Modify: `lib/flutter_sing_box_windows.dart:216-217`（`ProfileStorage()` → `CoreStorage()`）
- Test: `test/`（grep `ProfileStorage` 更新全部引用；无 profile_storage 专属测试文件，Windows 测试若引用需同步）

**Interfaces:**
- Produces（后续任务与 app 依赖的精确 API）:
  - `class CoreStorage`：单例（instance + factory，同现有模式）、`static void mockInit()`
  - `Future<Directory> getStorageDirectory()`（不变）
  - `Future<String> getProfilePath(int id)`（不变，`profiles/profile_<id>.json`）
  - `Future<File> getUsingConfig()` / `void setUsingConfig(String path)`（不变）
  - **新增** `void setSelectedProfileName(String name)` → `storage.setString('selected_profile_name', name)`
- 删除方法：`getSelectedProfile` / `setSelectedProfile` / `getProfile` / `addProfile` / `updateProfile` / `deleteProfile` / `getProfiles` / `getProfileIds` / `sort` / `generateProfileId` / `clear` / `_maxId`；`_Keys` 删 `maxId` / `selectedProfileId`，增 `selectedProfileName = 'selected_profile_name'`（`profilePrefix`、`usingConfig*` 保留）

- [ ] **Step 1: 写失败测试** `test/core_storage_test.dart`：用 `MemoryStorage`（`CoreStorage.mockInit()`）断言 `setSelectedProfileName('x')` 后 `CoreStorage().storage.getString('selected_profile_name') == 'x'`；断言 `setUsingConfig('/tmp')` 后 `getUsingConfig()` 路径含 `using_config.json`
- [ ] **Step 2: 跑测试确认失败** Run: `flutter test test/core_storage_test.dart`（类不存在，编译失败即预期）
- [ ] **Step 3: 实施改名与精简**：新文件只保留 Interfaces 列出的成员；类注释写明「路径契约 + Dart↔原生交接通道，非事实源」；全仓 grep `ProfileStorage` 清理引用（windows 实现、barrel）
- [ ] **Step 4: 跑测试与静态分析** Run: `flutter test && flutter analyze --fatal-infos`，均零失败零告警
- [ ] **Step 5: Commit** `git add -A && git commit -m "refactor!: ProfileStorage 精简为 CoreStorage 路径契约与交接通道"`

### Task 2 (A2): `ProfileService` 拆为纯「下载 + 解析」，删除 Profile/TypedProfile 模型

**Files:**
- Modify: `lib/src/core/services/profile_service.dart`
- Delete: `lib/src/data/models/database/profile.dart`、`profile.g.dart`、`typed_profile.dart`、`typed_profile.g.dart`（保留 `user_info.dart`）
- Modify: barrel 导出（移除 Profile/TypedProfile，保留 UserInfo）
- Test: `test/profile_link_parse_test.dart` 不受影响；新增 `test/profile_service_fetch_test.dart`

**Interfaces:**
- Consumes: `CoreStorage`（本任务后 ProfileService 不再调用它——下载解析不落盘）
- Produces（app 的 B7/B9 依赖）:
  ```dart
  class SubscriptionFetchResult {
    final SingBox singBox;        // 解析后的配置模型
    final String name;            // header/链接推断名
    final int outboundsCount;
    final String subscribeUrl;    // 规范化 link.toString()
    final String webPageUrl;
    final bool isLocalFile;
    final UserInfo? userInfo;
    final int lastUpdated;        // epoch ms（原 TypedProfile 构造处的取值来源）
  }
  Future<SubscriptionFetchResult> fetchAndParse({
    required Uri link,
    String? name,
    String? userAgent,
  })
  ```
- 删除 `importProfile`（持久化逻辑全部剥离）；`parseSubscribeLink` / `isLocalFile` 静态方法保留

- [ ] **Step 1: 写失败测试**：本地文件订阅（temp 文件写最小 sing-box JSON）经 `fetchAndParse` 返回非空 `singBox`、`isLocalFile == true`、`name` 为文件名；`parseSubscribeLink('C:\\a b\\c.yaml')` 用例保持
- [ ] **Step 2: 确认失败** Run: `flutter test test/profile_service_fetch_test.dart`
- [ ] **Step 3: 实施**：`fetchAndParse` 由现 `importProfile` 主体改造（下载、header 解析、`SingBoxConfigProvider.provide`、outboundsCount 统计逻辑原样搬移），组装 `SubscriptionFetchResult` 返回；grep 确认 Profile/TypedProfile 在插件 `lib/`+`test/` 无残余引用后删除模型与导出
- [ ] **Step 4: 验证** Run: `flutter test && flutter analyze --fatal-infos`
- [ ] **Step 5: Commit** `git commit -m "refactor!: ProfileService 拆为纯下载解析,删除 Profile/TypedProfile 模型"`

### Task 3 (A3): Kotlin 侧交接收缩

**Files:**
- Modify: `android/src/main/kotlin/com/clashsing/flutter_sing_box/utils/ProfileManager.kt`
- Modify: `android/src/main/kotlin/io/nekohasekai/sfa/bg/BoxService.kt:133-134, 232-233`
- Delete: `android/src/main/kotlin/com/clashsing/flutter_sing_box/cs/models/Profile.kt`（先 grep `cs.models.Profile` 确认无其他引用）

**Interfaces:**
- Produces: `ProfileManager.getSelectedProfileName(): String?`（读 MMKV 键 `selected_profile_name`）；删除 `getSelectedProfile` / `getAllKeys` / `getProfileKey` 与 `PROFILE_PREFIX`、`SELECTED_PROFILE_ID` 常量；`getUsingConfig()` 不变

- [ ] **Step 1: 实施改动**：BoxService 两处 `val profile = ProfileManager.getSelectedProfile()` → `val profileName = ProfileManager.getSelectedProfileName()`；`profile == null || !configFile.exists()` → `profileName == null || !configFile.exists()`；`lastProfileName = profile.name` → `lastProfileName = profileName!!`（判空分支已 return）
- [ ] **Step 2: 编译验证** Run: `cd example && flutter build apk --debug`，BUILD SUCCESSFUL
- [ ] **Step 3: Commit** `git commit -m "refactor(android): 原生侧改读 selected_profile_name 交接键,删除 Kotlin Profile 模型"`

### Task 4 (A4): 版本 4.0.0 与发版检查点

**Files:**
- Modify: `pubspec.yaml`（`version: 4.0.0`）、`CHANGELOG.md`

- [ ] **Step 1: 改版本与 CHANGELOG**（breaking 变更条目：CoreStorage、fetchAndParse、模型删除）
- [ ] **Step 2: 全量验证** Run: `flutter analyze --fatal-infos && flutter test`
- [ ] **Step 3: Commit** `git commit -m "chore: 发布 4.0.0"`
- [ ] **Step 4: 发版检查点（用户执行）**：合入 main 后推 `v4.0.0` tag 走插件 CI 链（analyze → test → subcheck → pub.dev publish）。**pub.dev 发布成功前，app 不得执行 Task B14。**

---

# Part B：clash_sing_app（SQLite + 迁移 + UI）

### Task 5 (B1): drift 基建（依赖、三表、数据库类、冒烟）

**Files:**
- Modify: `pubspec.yaml`（`drift: ^2.x`、dev `drift_dev`、`sqlite3_flutter_libs`；**启用** `dependency_overrides: flutter_sing_box: path: ../flutter_sing_box`）
- Create: `lib/src/storage/db/tables.dart`、`lib/src/storage/db/app_database.dart`、`lib/src/storage/db/db.dart`（barrel）
- Test: `test/storage/db/app_database_test.dart`

**Interfaces:**
- Produces:
  - `@DataClassName('ProfileEntry')` 的 `Profiles` 表、`@DataClassName('AppendRuleEntry')` 的 `AppendRules` 表、`@DataClassName('AppStateEntry')` 的 `AppState` 表——列定义逐列照抄 spec 4.2 代码块（`AppendRules.profileId` 可空外键 CASCADE + `@TableIndex(columns: {#profileId})`；`AppState` 单行 `id` 默认 1、`selectedProfileId` 可空外键 SET NULL）
  - `class AppDatabase extends _$AppDatabase`：单例 `AppDatabase.instance`；`LazyDatabase` 连接（Android=文档目录 / Windows=`getApplicationSupportDirectory()`，文件名 `clash_sing.db`）+ `NativeDatabase.createInBackground`；`schemaVersion = 1`；`MigrationStrategy.beforeOpen` 执行 `customStatement('PRAGMA foreign_keys = ON')`
  - 测试用 `AppDatabase(NativeDatabase.memory())`

- [ ] **Step 1: 写失败测试**：memory 库上 insert 一条 ProfileEntry + 查询返回；`PRAGMA foreign_keys` 开启断言（`customSelect` 查 `PRAGMA foreign_keys` 返回 1）
- [ ] **Step 2: 确认失败**（db 类不存在）Run: `flutter test test/storage/db/app_database_test.dart`
- [ ] **Step 3: 加依赖、写表与库类、`dart run build_runner build`、`flutter pub get`**；同时导出 schema 快照（`dart run drift_dev schema dump lib/src/storage/db/app_database.dart drift/`，产物 `drift/` 目录随仓库提交，为未来版本迁移测试铺路，见 spec 9）
- [ ] **Step 4: 验证** Run: `flutter test test/storage/db/app_database_test.dart && flutter analyze`
- [ ] **Step 5: Commit** `git commit -m "feat: 引入 drift 建库,定义 profiles/append_rules/app_state 三表"`

### Task 6 (B2): `ProfileRepository`

**Files:**
- Create: `lib/src/storage/db/profile_repository.dart`
- Test: `test/storage/db/profile_repository_test.dart`

**Interfaces:**
- Consumes: `AppDatabase`、`CoreStorage.getProfilePath`（A1）
- Produces:
  ```dart
  class ProfileRepository {
    ProfileRepository({AppDatabase? db, Future<String> Function(int id)? pathOf});
    List<ProfileEntry> getProfiles();                 // userOrder 升序
    ProfileEntry? getProfile(int id);
    int? get selectedProfileId;                        // app_state 行,无行/空列返回 null
    Future<int> addProfile({required ProfileEntry entry, required String configJson});
      // id 由 DB 自增；userOrder = 现有最大 +1；写文件用 pathOf（临时文件 + rename 原子替换）；
      // 首个订阅自动写选中态
    Future<void> updateProfile(ProfileEntry entry, {String? configJson}); // 有 configJson 时原子写文件
    Future<void> deleteProfile(int id);
      // 单事务：删行(CASCADE 清规则) → app_state SET NULL → 顺延 getProfiles().firstOrNull 为选中（无则空）
      // 事务成功后删配置文件（best-effort,不存在不抛）
    Future<void> reorderProfiles(List<ProfileEntry> ordered);  // 重写 userOrder = 索引
    Future<void> selectProfile(int id);               // upsert app_state(id:1)
  }
  ```
  默认 `pathOf` = `CoreStorage().getProfilePath`；测试注入临时目录函数。

- [ ] **Step 1: 写失败测试**（memory 库 + 注入 pathOf 到系统临时目录）：add→getProfiles 顺序；add 首个自动选中；delete 选中项后选中顺延且文件删除；delete 后该订阅 append_rules 行被 CASCADE 清除（预插规则行验证）；deleteProfile 后再 getProfile 为 null
- [ ] **Step 2: 确认失败** Run: `flutter test test/storage/db/profile_repository_test.dart`
- [ ] **Step 3: 实现**（文件写：`.tmp` 写入后 `rename`，目标父目录已由 getProfilePath 保证存在）
- [ ] **Step 4: 验证** Run: 同上 PASS；`flutter analyze`
- [ ] **Step 5: Commit** `git commit -m "feat: ProfileRepository——订阅行 CRUD/选中态事务/原子文件写"`

### Task 7 (B3): `AppendRuleRepository`

**Files:**
- Create: `lib/src/storage/db/append_rule_repository.dart`
- Test: `test/storage/db/append_rule_repository_test.dart`

**Interfaces:**
- Produces:
  ```dart
  class AppendRuleRepository {
    AppendRuleRepository({AppDatabase? db});
    List<AppendRuleEntry> globalRules();              // profileId IS NULL, position 升序
    List<AppendRuleEntry> rulesOf(int profileId);     // position 升序
    List<AppendRuleEntry> effectiveRules(int profileId);
      // 单查询 (profileId IS NULL OR profileId = ?)；返回顺序：订阅规则在前、全局在后，层内 position 升序
    Future<AppendRuleEntry> add({int? profileId, required String target,
      required String ruleType, required dynamic value});
      // position = 该层现有最大 +1；target 取值 'direct'|'reject'|'match'
    Future<void> delete(List<int> ids);               // 删后同层 position 重排为 0..n-1
  }
  ```

- [ ] **Step 1: 写失败测试**：global/rulesOf 过滤正确；`effectiveRules` 断言顺序 `[订阅p0, 订阅p1, 全局p0, 全局p1]`；add 各层独立递增 position；delete 后同层重排、他层不受影响
- [ ] **Step 2: 确认失败** Run: `flutter test test/storage/db/append_rule_repository_test.dart`
- [ ] **Step 3: 实现**
- [ ] **Step 4: 验证** Run: 同上 PASS；`flutter analyze`
- [ ] **Step 5: Commit** `git commit -m "feat: AppendRuleRepository——全局层+每订阅层统一表操作"`

### Task 8 (B4): 回退 resolver、`lastRunVersion`、`PubspecReader.buildNumber`

**Files:**
- Create: `lib/src/storage/settings_resolver.dart`
- Modify: `lib/src/storage/settings_storage.dart`（`int? get lastRunVersion` / `set lastRunVersion(int)`，键 `last_run_version`）
- Modify: `lib/src/common/pubspec_reader.dart`（`int get buildNumber`：version 按 `+` 切分取整，缺 `+N` 兜底 0）
- Test: `test/storage/settings_resolver_test.dart`

**Interfaces:**
- Produces:
  ```dart
  String resolveUserAgent(ProfileEntry p)     => p.userAgent ?? SettingsStorage().userAgent;
  String resolveTestUrl(ProfileEntry p)       => p.testUrl ?? SettingsStorage().testUrl
      ?? FlutterSingBoxConstants.defaultTestUrl;
  bool resolveAllowInsecure(ProfileEntry p)   => p.allowInsecure ?? SettingsStorage().allowInsecureConnections;
  ```

- [ ] **Step 1: 写失败测试**：三函数各覆盖「profile 定制值优先 / 空回退全局 / 全局空回退内置默认（仅 testUrl）」；`PubspecReader.buildNumber` 对 `2.1.0+82`→82、`2.1.0`→0
- [ ] **Step 2: 确认失败** Run: `flutter test test/storage/settings_resolver_test.dart`
- [ ] **Step 3: 实现**（SettingsStorage 沿用 `mockInit` 测试模式）
- [ ] **Step 4: 验证** Run: 同上 PASS；`flutter analyze`
- [ ] **Step 5: Commit** `git commit -m "feat: 按订阅回退 resolver 与 last_run_version/buildNumber 基础设施"`

### Task 9 (B5): `LegacyMigrator` 与迁移步骤注册表

**Files:**
- Create: `lib/src/storage/db/legacy_migrator.dart`、`lib/src/storage/db/migration_runner.dart`
- Test: `test/storage/db/legacy_migrator_test.dart`、`test/storage/db/migration_runner_test.dart`

**Interfaces:**
- Produces:
  ```dart
  class LegacyMigrator {
    LegacyMigrator({KeyValueStorage? profileStorage, KeyValueStorage? ruleStorage});
      // 缺省 MmkvStorage('cs_profile') / MmkvStorage('append-rule')；测试注入 MemoryStorage
    bool get hasData;
    Future<void> apply(AppDatabase db);   // 单事务按 id upsert；逐条 try/catch,损坏条目跳过并 AppLogger 记日志
  }
  /// 版本门槛步骤注册表；kV1MigrationBuild 冻结为本特性首发 build(当前 pubspec 为 82,
  /// 预计 83——发布前若 build 变化须同步此常量,check_release_ready.sh 可加校验)
  const int kV1MigrationBuild = 83;
  Future<void> migrateIfNeeded({required AppDatabase db, required int currentBuild});
    // 读 SettingsStorage().lastRunVersion;执行 sinceBuild > last(或 last==null) 的步骤;
    // 全部成功后 setInt last_run_version = max(last ?? 0, currentBuild);任一步骤抛错则不写标记
  ```
  Legacy JSON 解析（私有 DTO，字段名=旧模型 toJson 键）：profile 键 `profile_<id>` → `{id, order, name, outboundsCount, typed: {type, path, lastUpdated, autoUpdateInterval, subscribeUrl, webPageUrl}, userInfo: {upload, download, total, expire}}`；规则键 `append_rule_<n>` → `{index, name, value, target}`（target 为 `"direct"|"reject"|"match"`，未知值跳过）。
  映射：profile 行保号入库（`url = typed.subscribeUrl`、`autoUpdateInterval` 列承接、个性化列全 NULL）；规则行 `profileId = NULL`、`ruleType = name`、`position = 旧列表顺序 0..n`、`target/ruleType/value` 逐列；选中态 `selected_profile_id` → `app_state`；迁移末尾 `CoreStorage().setSelectedProfileName(选中名)`（无选中则删该键）。

- [ ] **Step 1: 写失败测试（migrator）**：MemoryStorage 造 2 个 profile（含 userInfo/typed）+3 条规则+选中键 → apply 后断言行数据逐列相等、规则 position 顺序、`hasData`、**迁移末尾已写 `selected_profile_name` 交接键（= 选中订阅名；无选中则键被删）**；损坏 JSON 条目与未知 target 跳过不炸；空存储 `hasData == false`；重复 apply 幂等（数据不变）
- [ ] **Step 2: 写失败测试（runner）**：`last==null` 执行 v1；`last==83` 时 `currentBuild=90` 不执行 v1（旧数据残留不再覆盖——伪造 ruleStorage 有数据断言 DB 无变化）；`last==83,currentBuild==90` 后标记写 90；步骤抛错标记不写
- [ ] **Step 3: 确认失败** Run: `flutter test test/storage/db/`
- [ ] **Step 4: 实现**
- [ ] **Step 5: 验证** Run: 同上 PASS；`flutter analyze`
- [ ] **Step 6: Commit** `git commit -m "feat: LegacyMigrator 一次性迁移与版本门槛步骤注册表"`

### Task 10 (B6): 启动链接入与依赖注入

**Files:**
- Modify: `lib/main.dart`（初始化链：MMKV 初始化与 `PubspecReader.init()` 之后、`runApp` 之前，await `migrateIfNeeded(db: AppDatabase.instance, currentBuild: PubspecReader().buildNumber)`；**删除** main.dart:81 `DioClient().allowBadCertificates = ...` 同步行）
- Modify: `lib/src/injection.dart`（注册 `AppDatabase`、`ProfileRepository`、`AppendRuleRepository` lazy 单例）

**Interfaces:**
- Consumes: B1/B2/B3/B4/B5 全部 Produces
- Produces: `sl<ProfileRepository>()` / `sl<AppendRuleRepository>()` / `sl<AppDatabase>()`

- [ ] **Step 1: 实施**（迁移调用包 try/catch：异常 AppLogger 记日志后继续 runApp，见 spec 8）
- [ ] **Step 2: 验证** Run: `flutter analyze && flutter test`（存量测试全绿）
- [ ] **Step 3: Commit** `git commit -m "feat: 启动链接入 DB 初始化与一次性迁移,移除 allowInsecure 全局同步"`

### Task 11 (B7): 四个订阅 Cubit 切换到 Repository

**Files:**
- Modify: `lib/src/blocs/subs/subs_cubit.dart`、`lib/src/blocs/subscription_item/subscription_item_cubit.dart`、`lib/src/blocs/profile/profile_cubit.dart`、`lib/src/blocs/subscription/add_subscription_cubit.dart`
- Modify: `lib/src/utils/merge_singbox_config.dart:14`（入口 `getSelectedProfile` → repository，详见 B8；本任务先保持 merge 可编译）
- Modify: `test/helpers/fake_flutter_sing_box.dart` / `noop_flutter_sing_box.dart`（若 fake 了 ProfileStorage）
- Test: 改造 `test/blocs/subs/subs_cubit_test.dart`、`test/blocs/subscription_item/subscription_item_cubit_test.dart`、`test/blocs/subscription/add_subscription_cubit_test.dart`、`test/blocs/profile/profile_cubit_test.dart`

**Interfaces:**
- Consumes: `ProfileRepository`（B2）、`ProfileService.fetchAndParse` + `SubscriptionFetchResult`（A2）、`resolveUserAgent`（B4）
- Produces: Cubit 公开 API 不变（UI 无感知）；内部存储全部走 `sl<ProfileRepository>()`
- 关键流程改写：
  - `AddSubscriptionCubit.saveSubscription`：`fetchAndParse(link, name, userAgent: resolveGlobalOrDefault)` → `repository.addProfile(entry: 由结果组装, configJson: jsonEncode(singBox.toJson()))`；新订阅无个性化（B11 加字段）。UA 参数本任务先传 `SettingsStorage().userAgent`（B9 再换 resolve）
  - `AddSubscriptionCubit.updateProfile`：`repository.updateProfile(entry.copyWith(name/url/autoUpdateInterval))`
  - `SubscriptionItemCubit`：`_load` 读 repository；`_getSingBox` 路径改 `CoreStorage().getProfilePath(id)`；`sync` 改 `fetchAndParse(link: Uri.parse(profile.url), name: profile.name, userAgent: ...)` → `repository.updateProfile(行.copyWith(outboundsCount/userInfo/lastUpdated/url), configJson:)`
  - `ProfileCubit._readSelectedProfileId` → `sl<ProfileRepository>().selectedProfileId ?? 0`；`select` → `repository.selectProfile`；`deleteSelected` 现状行为保留（含 TODO 注释一并迁移）
  - `SubsCubit` → `repository.getProfiles().map(id)` 等价替换
- 测试策略：沿用 fake/注入模式，cubit 测试用 memory 库 repository（helper 提供 `ProfileRepository.forTest()` 构造）

- [ ] **Step 1: 改造四个 Cubit 测试为失败态**（引用新数据源）
- [ ] **Step 2: 确认失败** Run: `flutter test test/blocs/subs test/blocs/subscription_item test/blocs/subscription test/blocs/profile`
- [ ] **Step 3: 实施切换**（逐 Cubit；`profile.typed.subscribeUrl` → `entry.url`、`profile.typed.path` → `CoreStorage().getProfilePath(entry.id)`、`profile.userInfo.x` → `entry.uploadBytes` 等列）
- [ ] **Step 4: 验证** Run: 同上 PASS + `flutter analyze` + `flutter test`（全量，暴露漏改调用点）
- [ ] **Step 5: Commit** `git commit -m "refactor: 订阅类 Cubit 全量切换 ProfileRepository"`

### Task 12 (B8): merge 改造（规则两层 + per-profile testUrl + 交接键）

**Files:**
- Modify: `lib/src/utils/merge_singbox_config.dart`
- Test: `test/utils/merge_singbox_config_test.dart`（改造存量 + 新增用例）

**Interfaces:**
- Consumes: `ProfileRepository`、`AppendRuleRepository.effectiveRules`、`resolveTestUrl`、`CoreStorage.setUsingConfig/setSelectedProfileName`
- 关键改写：
  - 入口：`sl<ProfileRepository>()` 取选中 `ProfileEntry`；配置文件路径 `CoreStorage().getProfilePath(id)`
  - `_mergeRules`：`effectiveRules(id)`；**最终 sing-box `route.rules` 顺序 = [订阅规则…, 全局规则…] 后接原规则**（订阅在前先匹配；实现用 `insertAll(0, 订阅+全局 拼接列表)`）；`AppendRuleEntry.target/ruleType/value` → 现 ruleMap 构造逻辑同构替换
  - `_mergeGlobalSettings`：`outbound.url = resolveTestUrl(entry)`
  - `_writeUsingConfig` 末尾：`CoreStorage().setSelectedProfileName(entry.name)`（与 `setUsingConfig` 同为唯一写点；两键写入均 best-effort——异常 AppLogger 记日志不阻断 merge，见 spec 8）
- 测试注入：merge 直接读 `sl<>`——测试沿用现有 `test/utils/merge_singbox_config_test.dart` 的注入模式改造（memory 库 + SettingsStorage.mockInit）

- [ ] **Step 1: 写/改失败测试**：全局 1 条 + 订阅 2 条 → 断言生成 rules 前三条为 [订阅p0, 订阅p1, 全局p0] 且构造字段（outbound/action）正确；profile.testUrl 覆盖 urltest 出站、profile 空回退全局、全局空回退默认；merge 后 `CoreStorage` 交接键已写（mockInit + 断言 name 键）
- [ ] **Step 2: 确认失败** Run: `flutter test test/utils/merge_singbox_config_test.dart`
- [ ] **Step 3: 实施改写**
- [ ] **Step 4: 验证** Run: 同上 PASS + `flutter test` + `flutter analyze`
- [ ] **Step 5: Commit** `git commit -m "feat: merge 接入两层附加规则与按订阅 testUrl,统一写交接键"`

### Task 13 (B9): 下载链按订阅 resolve（UA / allowInsecure）

**Files:**
- Modify: `lib/src/blocs/subscription/add_subscription_cubit.dart`、`lib/src/blocs/subscription_item/subscription_item_cubit.dart`
- Modify: `lib/src/ui/subs/tv/web_import_page_tv.dart`（grep `userAgent`，如有直读 `SettingsStorage().userAgent` 处改为全局默认语义注释——TV 导入是新建订阅，无 profile，保持全局值）
- Test: `test/blocs/subscription_item/subscription_item_cubit_test.dart`（新增用例）

**Interfaces:**
- Consumes: `resolveUserAgent` / `resolveAllowInsecure`（B4）、`DioClient().allowBadCertificates`（插件，可写字段）
- 语义：每次 `fetchAndParse` 前：`DioClient().allowBadCertificates = resolveAllowInsecure(entry)`；UA 传 `resolveUserAgent(entry)`。新建订阅（无 entry）用全局设置值。`fetchAndParse` 是 await 串行调用，单 isolate 无并发窗口。

- [ ] **Step 1: 写失败测试**：memory 库造 profile（allowInsecure=true）→ 调 sync 前置路径（或抽出的 `_prepareDownload(entry)` 可测函数）→ 断言 `DioClient().allowBadCertificates == true`；另一 profile false → false
- [ ] **Step 2: 确认失败** Run: `flutter test test/blocs/subscription_item/subscription_item_cubit_test.dart`
- [ ] **Step 3: 实施**（两个 Cubit 的下载调用点；注意 `kDebugMode ||` 恒放行仅 debug，注释说明测试在 debug 下不断言真实拦截，只断言字段被赋值）
- [ ] **Step 4: 验证** Run: 同上 PASS + `flutter test` + `flutter analyze`
- [ ] **Step 5: Commit** `git commit -m "feat: 订阅下载按 profile resolve UA 与证书校验策略"`

### Task 14 (B10): 规则页参数化（全局 / 每订阅共用组件）

**Files:**
- Modify: `lib/src/blocs/append_rules/append_rules_cubit.dart`（构造增 `int? profileId`——null=全局；state 的 `indices` → `List<AppendRuleEntry> rules`；`toggle/deleteSelected/afterAdd/selectAll` 改按 entry.id）
- Modify: `lib/src/blocs/append_rules/add_rule_cubit.dart`（增 `int? profileId` 透传 repository.add）
- Modify: `lib/src/ui/append_rules/append_rules_page.dart` + `mobile/append_rules_page_mobile.dart`（构造透传 profileId）
- Modify: `lib/src/common/app_router.dart`（`/append_rules` 路由解析可选 `profileId` query 参数）
- Test: 改造 `test/ui/append_rules/append_rules_page_test.dart`、`test/blocs/append_rules/add_rule_cubit_test.dart`

**Interfaces:**
- Consumes: `AppendRuleRepository`（B3）
- Produces: `AppendRulesCubit({int? profileId})`；路由 `/append_rules?profileId=N`（无参=全局规则页，main 页三形态入口不变）

- [ ] **Step 1: 改造测试为失败态**（全局模式行为等价 + 带 profileId 模式只显示该订阅规则）
- [ ] **Step 2: 确认失败** Run: `flutter test test/ui/append_rules test/blocs/append_rules`
- [ ] **Step 3: 实施**
- [ ] **Step 4: 验证** Run: 同上 PASS + `flutter test` + `flutter analyze`
- [ ] **Step 5: Commit** `git commit -m "feat: 附加规则页支持全局/每订阅双数据域"`

### Task 15 (B11): 订阅编辑页个性化设置区

**Files:**
- Modify: `lib/src/blocs/subscription/add_subscription_state.dart`（增 `userAgent` / `testUrl` / `allowInsecure` 三可空字段 + update 方法）、`add_subscription_cubit.dart`（编辑模式初始化三字段；`updateProfile` 保存 `entry.copyWith`）
- Modify: `lib/src/ui/subscription/mobile/subscription_page_mobile.dart`（表单（名称/链接/间隔）后新增「个性化设置」区：UA 与测速 URL 文本框（空=跟随全局，占位文案显示当前全局值）、allowInsecure 三态开关（跟随全局/开/关）；区尾 ListTile「本订阅的附加规则」→ `context.push('/append_rules?profileId=${widget.profileId}')`；仅编辑模式（profileId != null）展示）
- Test: `test/blocs/subscription/add_subscription_cubit_test.dart`（保存个性化字段用例）+ 新增 widget 测试 `test/ui/subscription/subscription_page_personalization_test.dart`

**Interfaces:**
- Consumes: `ProfileRepository`、`SettingsStorage`（全局值展示）、resolver（占位文案）
- Produces: 编辑订阅可保存/清空三字段（清空 = 回退全局）

- [ ] **Step 1: 写失败测试**：cubit 保存三字段 → repository 行更新；widget 测试：编辑模式渲染三控件与规则入口、新建模式不渲染个性化区
- [ ] **Step 2: 确认失败** Run: `flutter test test/blocs/subscription test/ui/subscription`
- [ ] **Step 3: 实施**（三态开关 UI：`null` 跟随 / true / false，交互形式实现者定，遵循现有页面组件风格）
- [ ] **Step 4: 验证** Run: 同上 PASS + `flutter test` + `flutter analyze`
- [ ] **Step 5: Commit** `git commit -m "feat: 订阅编辑页个性化设置区(UA/测速URL/证书校验/订阅规则入口)"`

### Task 16 (B12): 文案与 l10n（全局默认语义 + 规则页标题）

**Files:**
- Modify: `lib/l10n/app_zh.arb`、`app_en.arb`、`app_zh_Hant.arb`；`lib/src/ui/global_settings/mobile/global_settings_page_mobile.dart`（UA/测速/证书三项标签改「默认」前缀语义）；`append_rules_page` 标题按数据域切换（全局规则 / 本订阅规则）
- 生成: `flutter gen-l10n`

**Interfaces:**
- Consumes: B10/B11 的文案键
- Produces: 新 l10n 键（命名 `globalSettingsDefaultUserAgent`、`globalSettingsDefaultTestUrl`、`globalSettingsDefaultAllowInsecure`、`appendRulesGlobalTitle`、`appendRulesProfileTitle`、`subscriptionPersonalization*`、`followGlobalDefault` 等实施时按需定，zh 为模板）

- [ ] **Step 1: 实施 ARB 与页面文案替换**（三语言同步，zh 模板先行）
- [ ] **Step 2: 验证** Run: `flutter gen-l10n && flutter analyze && flutter test`
- [ ] **Step 3: Commit** `git commit -m "feat: 全局默认语义文案与规则页标题 l10n(三语言)"`

### Task 17 (B13): 清理旧存储与全量验证

**Files:**
- Delete: `lib/src/storage/append_rule_storage.dart`、`lib/src/data/models/append_rule.dart`（+ `.g.dart`）
- Modify: 全仓 grep `AppendRuleStorage` / `AppendRule(` 清理残余引用；`dart run build_runner build`
- Test: 删除失去对象的测试引用

**Interfaces:**
- Consumes: B7-B12 完成后无残余依赖
- 手动验证清单（本任务输出，执行者标注结果）：
  1. Android 真机/模拟器：旧版（2.1.0）造 2 订阅 + 3 全局规则 → 安装新版 → 订阅/规则/选中态完整、通知栏名字正确
  2. 全新安装：空列表可正常添加订阅
  3. 无 UI 启动：`adb shell am start-foreground-service`（或开机自启）→ 通知栏显示选中订阅名
  4. Windows：`flutter run -d windows` 全流程（添加/编辑个性化/合并/启停）
  5. TV 模拟器：照 `docs/superpowers/tv-verify-checklist.md` 跑 subs/设置相关项

- [ ] **Step 1: 删除旧类与模型、清理引用**
- [ ] **Step 2: 全量验证** Run: `flutter analyze && flutter test`，全绿
- [ ] **Step 3: 执行手动验证清单并记录**
- [ ] **Step 4: Commit** `git commit -m "refactor: 删除 AppendRuleStorage 与旧 AppendRule 模型,迁移收尾"`

### Task 18 (B14): 发版准备（依赖切换与就绪检查）

**Files:**
- Modify: `pubspec.yaml`（`flutter_sing_box: ^4.0.0`；`dependency_overrides` **注释还原**）

**Interfaces:**
- 前置：Task A4 的 pub.dev 4.0.0 已发布

- [ ] **Step 1: 切换依赖并验证** Run: `flutter pub get && flutter analyze && flutter test`
- [ ] **Step 2: 发版就绪检查** Run: `./scripts/check_release_ready.sh`（override 未启用、无遗留）
- [ ] **Step 3: Commit** `git commit -m "chore: 切换 flutter_sing_box 4.0.0 发布版依赖,还原本地联调配置"`
- [ ] **Step 4: 发版检查点（用户执行）**：确认 `kV1MigrationBuild == 本次发布 pubspec build number` 后按仓库发版流程推 tag

---

## 任务依赖图

```
A1 → A2 → A3 → A4（插件 4.0.0 发版）
B1（需 A1-A2 已在工作区,override 启用）→ B2 → B3 → B4 → B5 → B6 → B7 → B8 → B9
                                    B7 → B10 → B11 → B12 → B13 → B14（需 A4 完成）
```

Part B 各任务依赖前序 Produces；B10/B11 依赖 B7 的 Cubit 切换，B12 依赖 B10/B11 的文案键。
