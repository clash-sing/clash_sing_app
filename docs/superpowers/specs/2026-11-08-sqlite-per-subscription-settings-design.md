# 结构化数据迁移 SQLite + 按订阅个性化设置设计

- 日期：2026-11-08
- 状态：已确认（用户 2026-11-08 批准；实施计划见 `docs/superpowers/plans/2026-11-08-sqlite-per-subscription-settings.md`）
- 涉及仓库：`clash_sing_app`（主）、`flutter_sing_box`（精简发版）；`clash_sing_service` 不动
- 参考设计：`/Users/haonet/projs_3rd/SagerNet/sing-box-for-android`（SFA，Room/SQLite）

## 1. 意图与动因

当前个性化设置（User-Agent、测速 URL、跳过证书校验、附加规则）均为全局生效，对所有订阅一刀切，不合理——不同订阅站点的 UA 策略、证书状况、测速地址、路由规则诉求各不相同。同时这些结构化数据全部塞在 MMKV 键值存储里（`append_rule_<n>`、`profile_<id>` 字符串键 + JSON 编码模拟表 + 手工自增索引），维护成本高。

参考 SFA 的数据库设计（Room 实体表承载结构化数据、每订阅字段内嵌 profile 行、版本化 Migration），将结构化数据迁入 app 层 SQLite，并把个性化设置改为「全局默认 + 按订阅覆盖」两层模型。

## 2. 已确认的关键决策

| 决策点 | 结论 |
|--------|------|
| 迁移范围 | **只迁结构化数据**（订阅、按订阅设置、附加规则、选中态）；主题/语言等纯键值偏好留在 MMKV |
| 订阅归属 | **app 完全接管**订阅元数据；插件 `ProfileStorage` 精简为路径契约 + 交接通道，随 major 发版 |
| 按订阅字段 | UA、testUrl、allowInsecure、附加规则 + 预留 autoUpdate / autoUpdateInterval 列 |
| 回退语义 | 按订阅值为空 → 回退全局设置（全局 UA/testUrl/allowInsecure 保留为默认值）|
| 附加规则模型 | **全局层 + 每订阅叠加**（全局规则对所有订阅生效，每订阅可再追加）；现有全局规则原地保留，不复制 |
| 订阅文件存储 | **SQLite 只存元数据，配置体留在文件系统**（`profiles/profile_<id>.json`，SFA 同款路径派生） |
| 原生交接 | Android 原生不碰 SQLite；`cs_profile` MMKV 收缩为交接通道（`using_config` + `selected_profile_name` 两键） |
| 迁移标记 | `last_run_version`（int，pubspec build number，如 `2.1.0+82` 存 `82`），数据驱动区分升级/全新安装 |
| SQLite 选型 | **drift**（类型化表 + 编译期校验 + 版本化迁移，Room 的 Flutter 对应物；项目已重度 build_runner） |

## 3. 总体架构与职责边界

```
┌─ clash_sing_app（Dart）─────────────────────────────────────┐
│                                                             │
│  UI/Blocs ──► Repository 层 ──► drift SQLite（唯一事实源）   │
│  （订阅编辑页、规则页、          profiles / append_rules /    │
│   全局设置页回退默认）           app_state                   │
│                                                             │
│  MMKV 保留：app-settings（主题/语言/全局默认 UA/构建号等）    │
└──────────────┬──────────────────────────────────────────────┘
               │ merge / 切换选中 / 更名后重写（唯一写点，可重建）
               ▼
┌─ flutter_sing_box ──────────────────────────────────────────┐
│  cs_profile MMKV（交接通道，非事实源）：                      │
│    using_config（目录） + selected_profile_name（通知栏用）  │
│                                                             │
│  Android 原生 BoxService：读 MMKV 两键自给自足，无 UI 可启动  │
│  Windows 纯 Dart：installService 读 using_config → helper.json│
└─────────────────────────────────────────────────────────────┘
```

**无 UI 启动约束**（用户明确要求）：用户可绕过 Dart 直接启动 VPN 服务（系统快捷方式/开机自启/服务被系统回收后重启），因此原生服务必须能独立定位配置——这正是保留 MMKV 交接通道而非显式传参的原因；且原生侧 MMKV 依赖本就存在（`cs_settings` 实例，`SettingsManager` 在读），`cs_profile` 收缩后无新增边际成本。

**两仓库职责变化**：

| 仓库 | 迁移后职责 | 移除的内容 |
|------|-----------|-----------|
| `clash_sing_app` | 订阅/规则/选中态的全部 CRUD、合并逻辑、按订阅设置 UI、数据迁移 | 对插件 profile CRUD API 的依赖 |
| `flutter_sing_box` | 内核交互、路径契约（存储根/profiles 目录/using_config）、交接通道写入 API | profile 元数据 CRUD、`selected_profile_id` 键、Kotlin `cs.models.Profile` 类 |

**MMKV 实例去向**：`app-settings`（全局偏好，保留）、`cs_settings`（插件全局设置，原生在读，保留）、`append-rule`（迁 SQLite 后实例废弃）、`cs_profile`（收缩为交接通道两键）。

## 4. 数据库与存储层设计

### 4.1 依赖与集成

- 依赖：`drift` + `drift_dev`（dev，走现有 build_runner）+ `sqlite3_flutter_libs`（Android/Windows 原生 sqlite3，含 armeabi-v7a 预编译，32 位车道无影响）。
- 连接：`LazyDatabase` + `NativeDatabase.createInBackground`（后台 isolate，merge 不卡 UI）。
- DB 文件：文件名 `clash_sing.db`；Android = 文档目录（与 `profiles/` 同级）；Windows = `getApplicationSupportDirectory()`（**不用**缓存目录——缓存可被系统清理，DB 必须持久；`profiles/` 与 `using_config.json` 留在缓存目录是现状，不动）。
- 代码位置：`lib/src/storage/db/`（`database.dart` / `tables.dart` / DAO 或 Repository）。

### 4.2 表结构（v1 起点）

```dart
class Profiles extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get userOrder => integer()();
  TextColumn get name => text()();
  TextColumn get url => text()();
  DateTimeColumn get lastUpdated => dateTime().nullable()();
  IntColumn get outboundsCount => integer().nullable()();
  // 订阅用量（subscription-userinfo）
  IntColumn get uploadBytes => integer().nullable()();
  IntColumn get downloadBytes => integer().nullable()();
  IntColumn get totalBytes => integer().nullable()();
  IntColumn get expireAt => integer().nullable()();            // epoch 秒
  // 按订阅个性化（可空 = 未自定义 → 回退全局设置）
  TextColumn get userAgent => text().nullable()();
  TextColumn get testUrl => text().nullable()();
  BoolColumn get allowInsecure => boolean().nullable()();      // null = 跟随全局
  BoolColumn get autoUpdate => boolean().nullable()();         // 预留
  IntColumn get autoUpdateInterval => integer().nullable()();  // 预留
  TextColumn get webPageUrl => text().nullable()();            // 订阅主页链接（header profile-web-page-url；2026-11-09 勘误补列，迁移承接 typed.webPageUrl）
}

@TableIndex(columns: {#profileId})
class AppendRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId => integer().nullable()
      .references(() => Profiles, onDelete: KeyAction.cascade)(); // null = 全局规则
  IntColumn get position => integer()();
  TextColumn get target => text()();   // direct / reject / match
  TextColumn get ruleType => text()(); // domain / ip_cidr / ...
  TextColumn get value => text()();
}

class AppState extends Table {  // 单行表，id 恒为 1
  IntColumn get id => integer().withDefault(const Constant(1))();
  IntColumn get selectedProfileId => integer().nullable()
      .references(() => Profiles, onDelete: KeyAction.setNull)();
}
```

设计要点：

- **实现勘误（2026-11-08，drift 2.35 适配）**：外键写法用 `references(Profiles, #id, onDelete: KeyAction.cascade)`（旧闭包 `references(() => Profiles, ...)` 在 drift 2.35 会静默丢弃外键，drift_dev 仅告警）；`@TableIndex` 需显式 `name`；原生 sqlite3 由 `sqlite3` 3.9.0 经 native assets 提供（`sqlite3_flutter_libs` 已 EOL 空包，弃用）——CI 三车道（含 armeabi-v7a）推 tag 前需 workflow_dispatch 验证。
- **规则独立成表**：全局层没有宿主 profile 行（无法塞 profiles 的 JSON 列）；单条增删改不需读改写整串；`ON DELETE CASCADE` 让删订阅自动清规则由数据库保证；merge 一次查询 `WHERE profile_id IS NULL OR profile_id = ?`。
- **按订阅设置作为 profiles 列**（不分第三张表）：与订阅严格 1:1、总是一起读写，分表只有 JOIN 成本零收益。SFA 同款内嵌思路（它用 blob 列，本设计用真列：可查询，演进即 `ALTER TABLE ADD COLUMN`，对应 SFA `MIGRATION_1_2` 模式，drift 版本化迁移原生支持）。
- **选中态 `SET NULL` 外键**：删除选中订阅时 DB 层自动置空，repository 在同一事务里顺延到下一个订阅（或保持空）。
- **路径不设列**：由 `id` 派生 `<存储根>/profiles/profile_<id>.json`（沿用现有命名，存量文件零迁移）。
- **域模型策略**：直接使用 drift 生成的数据类（final 字段 + copyWith），不另做 freezed 映射层。
- 版本迁移策略：`schemaVersion = 1` 起步，`MigrationStrategy.beforeOpen` 开外键；未来加列/表走 `onUpgrade` + drift schema 快照测试。

### 4.3 Repository 层

API 形态贴近现有 `ProfileStorage`，最小化调用点改动：

```dart
class ProfileRepository {
  List<Profile> getProfiles();                 // 按 userOrder
  Profile? getProfile(int id);
  Future<int> addProfile(Profile p);           // 含写配置文件（临时文件 + rename 原子替换）
  Future<void> updateProfile(Profile p);
  Future<void> deleteProfile(int id);          // 事务：删行(CASCADE 清规则) + 选中态顺延 + 删配置文件
  Future<void> reorderProfiles(List<Profile>);
  int? get selectedProfileId;
  Future<void> selectProfile(int id);
}

class AppendRuleRepository {
  List<AppendRule> globalRules();
  List<AppendRule> rulesOf(int profileId);
  List<AppendRule> effectiveRules(int profileId);  // 全局 + 本订阅，一次查询
  Future<AppendRule> add({int? profileId, required target, required ruleType, required value});
  Future<void> delete(List<int> ids);              // 按 id 删，position 重排
}
```

### 4.4 回退解析（单一 helper，UI 展示与消费点共用）

```dart
String resolveUserAgent(Profile p) =>
    p.userAgent ?? SettingsStorage().userAgent;
String resolveTestUrl(Profile p) =>
    p.testUrl ?? SettingsStorage().testUrl ?? FlutterSingBoxConstants.defaultTestUrl;
bool resolveAllowInsecure(Profile p) =>
    p.allowInsecure ?? SettingsStorage().allowInsecureConnections;
```

## 5. 插件侧改动与跨仓库发版链

### 5.1 Dart 侧：`ProfileStorage` → `CoreStorage`

职责收缩为「路径契约 + 交接通道」，随 major 版本改名：

| 保留/新增 | 移除 |
|-----------|------|
| `getStorageDirectory()`（存储根：Android 文档目录 / Windows 缓存目录） | `getProfiles` / `getProfile` / `addProfile` / `updateProfile` / `deleteProfile` / `getProfileIds` / `sort` / `generateProfileId` / `clear` |
| `getProfilePath(id)`（`profiles/profile_<id>.json` 派生） | `getSelectedProfile` / `setSelectedProfile`（选中态归 app DB） |
| `getUsingConfig()` / `setUsingConfig()` | |
| **新增** `setSelectedProfileName(String)`（写交接键） | |

路径契约留在插件的理由：存储根目录的选择同时被 Dart 侧与 Kotlin 原生侧依赖，插件是这份契约的唯一持有者。

迁移代码读取旧数据的方式：app 的迁移器直接用插件公开的 `MmkvStorage('cs_profile')` 开同名实例读原始 `profile_<id>` JSON 自行解析（Dart 侧现状即如此开实例，无新增风险；插件不留 deprecated API）。

### 5.2 Kotlin 侧（约 10 行）

- `ProfileManager.getSelectedProfile()` → `getSelectedProfileName(): String?`（读 `selected_profile_name` 键）；删除 `getAllKeys`、`PROFILE_PREFIX` / `SELECTED_PROFILE_ID` 常量。
- `BoxService`：`profile == null` 的 `stopAndAlert(EmptyConfiguration)` 行为不变，判空对象换成名字字符串；`lastProfileName = profile.name` → 直接用名字字符串。
- 删除 `cs/models/Profile.kt`（kotlinx 模型类，实施时 grep 确认无残余引用）。
- `PluginManager` 的 MMKV 双实例初始化**不动**（`cs_settings` 原生仍在读）。

### 5.3 Windows / helper

零改动（`installService` 读 using_config 写 helper.json 的链路原样；`clash_sing_service` 不动）。

### 5.4 发版顺序

插件先发新 major（analyze → test → subcheck → pub.dev）→ app 基于新版开发（期间 `dependency_overrides`，发版前注释还原，`check_release_ready.sh` 拦截）→ app 发版。

## 6. MMKV → SQLite 数据迁移

### 6.1 迁移标记：`last_run_version`

- 键：`last_run_version`（app-settings MMKV，**int**，存 pubspec build number——`2.1.0+82` 存 `82`；整数比较取代三段式版本号解析）。
- 语义：最后一次成功完成数据迁移的 build number；**只增不减**。
- 迁移模型：**版本门槛的步骤注册表**——每个迁移步骤登记 `sinceBuild`（该步骤随哪个 build 发布），每次启动只执行 `sinceBuild > last_run_version` 的步骤。这样「旧 MMKV 数据永不删除」才安全：已执行过的步骤不会因未来版本升级而重跑，过期旧数据不会被重新扫描覆盖（若每次都全量扫描，build 82→85 的升级会用残留的 `profile_*` 旧键覆盖用户在新版里的修改）。
- 本版（v1 步骤）：`LegacyMigrator`（MMKV → SQLite 一次性搬迁），**数据驱动**区分升级/全新安装。

**前提条件**：build number 每次发版单调递增（本项目发版即改 pubspec `version: X.Y.Z+N`，正常运营满足）。可选防线：`check_release_ready.sh` 增加发版时校验 build number 大于上一次 release（实施计划可选项）。

`PubspecReader` 扩展 build number 解析（`split('+')` 取整，缺 `+N` 兜底 0 防本地调试构建异常）。

### 6.2 流程（main.dart 启动链，MMKV init 之后 await）

```dart
Future<void> migrateIfNeeded() async {
  final last = settings.getInt('last_run_version');
  // 步骤注册表：本版只有 v1（LegacyMigrator）；未来迁移按 sinceBuild 追加
  final steps = <MigrationStep>[
    MigrationStep(sinceBuild: kV1Build, run: (db) => runLegacyMigration(db)),
  ];
  final pending = steps.where((s) => last == null || s.sinceBuild > last);
  if (pending.isEmpty) return;                          // 快路径：无待执行步骤
  for (final step in pending) {
    await step.run(db);   // v1 内部数据驱动：扫旧 MMKV，有则迁，无则空转
  }
  // 全部成功后写标记；只增不减（防本地低版本调试构建把标记写低导致重跑）
  settings.setInt('last_run_version', max(last ?? 0, currentBuild));
}
```

| 场景 | v1 步骤行为 | 标记 |
|------|------------|------|
| 旧版升级（`last == null`，有旧键） | 事务内迁移 | 置当前 build |
| 全新安装（`last == null`，无旧键） | 空转（只建表） | 置当前 build |
| 本版之后的版本升级（`last >= v1Build`） | v1 不再执行（门槛挡住），仅执行新登记的步骤 | 置当前 build |

- 全新安装打开 `cs_profile` / `append-rule` 的 `MmkvStorage` 会惰性创建空实例文件（几 KB，无害）；实施时若 mmkv 绑定暴露实例存在性检查则先查再开。
- **反向边界**：标记在但库为空（用户手动删 DB 文件）→ 信任标记按空库处理，**不做自动复活**——无法区分"DB 被误删"与"用户删光了订阅"，后者误触发复活会还原用户刚删的数据。Android"清除数据"同时抹 MMKV 与 DB（同目录），天然一致。

### 6.3 数据映射

| 旧（MMKV） | 去向 |
|------------|------|
| `cs_profile` 的 `profile_<id>` JSON | → `profiles` 行，**id 保号迁移**（配置文件按 id 派生路径，存量文件无缝衔接）；个性化列全置 NULL（= 跟随全局，老用户无感） |
| `cs_profile` 的 `selected_profile_id` | → `app_state.selected_profile_id` |
| `cs_profile` 的 `max_id` | 废弃（AUTOINCREMENT 自管） |
| `append-rule` 的 `append_rule_<n>` | → `append_rules` 行，`profile_id = NULL`（全局层）；id 不保号，`position` 按旧列表顺序重排 |
| `app-settings` 的 `user_agent` / `test_url` / `allow_insecure_connections` | **不迁**——保留为全局默认（回退源） |
| （新增）`cs_profile` 的 `selected_profile_name` | 迁移末尾由选中 profile 写入，原生通知栏立即可用 |

**旧数据不删**：`profile_*` 键与 `append-rule` 实例全部保留——降级旧版仍可读回旧视图（新版期间改动丢失，可接受）；彻底清理留给未来版本。

实现形态：独立 `LegacyMigrator` 类（注入 `MmkvStorage` + DB 连接），`MemoryStorage` 构造旧数据即可单测。Windows 与 Android 同一代码路径，无平台分支。

## 7. UI / Bloc / 合并逻辑改动

### 7.1 消费点总表

| 消费点 | 现状 | 改为 |
|--------|------|------|
| `merge_singbox_config._mergeRules`（utils/merge_singbox_config.dart:52） | `AppendRuleStorage().allRules()` | `effectiveRules(selectedId)` |
| `merge._mergeGlobalSettings` | `SettingsStorage().testUrl` | `resolveTestUrl(profile)` |
| `merge` 入口 / `_writeUsingConfig` | `ProfileStorage().getSelectedProfile()` 等 | `ProfileRepository` + `CoreStorage`；merge 末尾统一写 `selected_profile_name` 交接键（与 `setUsingConfig` 同处，唯一写点） |
| `add_subscription_cubit.dart:60` / `subscription_item_cubit.dart:93` 的 UA | `SettingsStorage().userAgent` | `resolveUserAgent(profile)` |
| allowInsecure | main.dart 启动时全局同步到 DioClient | 移除全局同步；下载请求按 `resolveAllowInsecure(profile)` **单请求覆盖**（不同订阅证书策略互不影响） |

**附加规则合并顺序语义**：sing-box 规则自上而下先匹配先赢，因此**订阅规则排在全局规则前面**（具体覆盖一般），各层内部按 `position`（全局层与每订阅层的 `position` 各自独立编号，互不排序）。

### 7.2 UI 改动

1. **订阅编辑页**新增"个性化设置"区：User-Agent / 测速 URL / 跳过证书校验三项，空值占位文案"跟随全局默认"；该区尾部放"本订阅的附加规则"入口 → 复用现有规则页组件（带 `profileId` 参数），全局/订阅共用一套页面与 Cubit，仅数据域不同。
2. **现有规则页**（main 页入口）保持入口不变，语义变为"全局规则"（标题文案微调）。
3. **新增订阅流程不扩展字段**（仍只 URL + 名称），个性化设置放在添加后的编辑页——降低添加摩擦。
4. **全局设置页**：UA / testUrl / allowInsecure 三项保留，文案改为"默认"语义（l10n zh / en / zh_Hant 同步）。
5. **TV 形态**：subscription / append_rules 本无 TV 专属实现（复用 mobile），新 UI 跟随现状复用，不另做 TV 形态；TV 验证清单（`docs/superpowers/tv-verify-checklist.md`）照跑。

### 7.3 Bloc / 存储类改动

| 类 | 改动 |
|----|------|
| `SubsCubit` / `SubscriptionItemCubit` / `ProfileCubit` / `AddSubscriptionCubit` | 存储依赖 `ProfileStorage` → `ProfileRepository`（API 形态贴近，机械替换） |
| `AppendRulesCubit` / `AddRuleCubit` | 增加 `profileId?` 维度 |
| `GlobalSettingsCubit` | 保留三项全局默认；新增 `lastRunVersion` 读写 |
| `SettingsStorage` | 新增 `lastRunVersion`（int，键 `last_run_version`） |
| `AppendRuleStorage` | 迁移完成后**删除** |
| `main.dart` | 启动链插入 DB init + `migrateIfNeeded()`；移除 allowInsecure 全局同步 |

## 8. 错误处理

| 故障 | 策略 |
|------|------|
| DB 打开/损坏 | 记 AppLogger；损坏时删除 DB 文件重建空库（数据可重新订阅） |
| 一次性迁移失败 | 不写 `last_run_version`，下次启动重试；本次以空库运行不打断首启 |
| 单条旧 profile JSON 损坏 | 跳过 + 日志，不中断整体迁移 |
| 交接键写入失败 | best-effort，记日志（原生最多显示旧名字，下次 merge 自愈） |
| 订阅配置文件写失败 | 临时文件 + rename 原子替换；失败抛给 Cubit error 态，与网络错误同路径 |
| Repository 异常 | 各 Cubit 已有 error 态模式，沿用 |

## 9. 测试

**插件仓库**：
- `CoreStorage`（精简后）单测：路径派生 / using_config / `selected_profile_name` 键。
- 清理失去对象的旧 profile CRUD 测试；subcheck 回归门照跑。
- Kotlin 改动手动验证：无 UI 启动（adb 直启 service / 开机自启后通知栏名字正确）。

**app 仓库**：
- drift schema 快照导出 + 迁移测试（v1 起步，为未来版本铺路）。
- Repository 单测（`NativeDatabase.memory()`）：重点覆盖 `deleteProfile` 的 CASCADE 清规则 + 选中态顺延同事务。
- `LegacyMigrator` 单测（`MemoryStorage` 造旧数据）：多 profile 迁移 / 选中态 / 全局规则 / 损坏条目跳过 / 全新安装空转 / 重复执行幂等。
- merge 单测：规则顺序（订阅先于全局、组内 position）、per-profile testUrl 覆盖。
- resolver 单测：回退链 profile → 全局 → 内置默认。
- 改造存量测试：append_rule / subs / subscription bloc 相关。
- 手动：Android 手机 + TV 模拟器（tv-verify-checklist）+ Windows；升级安装（旧版造数据 → 装新版验证迁移）与全新安装双路径。

**过程约束**（工作区规则）：改符号前 GitNexus `impact` 分析、提交前 `detect_changes`。

## 10. 风险与交付切分

- **回滚安全**：旧 MMKV 数据全程不删，降级旧版仍可读回旧视图（新版期间改动丢失，可接受）。
- **PR 切分**：① 插件精简 + 新 major 发版（先行合入并发布）；② app 侧 SQLite + 迁移 + UI（依赖 ①）。
- **不受影响面**：helper / `clash_sing_service` / 32 位车道（MMKV 仍在，mmkv 1.3.17 降级逻辑保留）。

## 11. 非目标（anti-goals）

- 不迁全局纯偏好（主题/语言/日志级别/托盘/退出行为等）到 SQLite。
- 不将订阅配置文件内容以 blob 存入 SQLite。
- 不动 `clash_sing_service`、Windows helper 链路、`using_config.json` 文件机制。
- 不清理旧 MMKV 数据（留给未来版本）。
- 不为新增 UI 做 TV 专属形态（跟随现有复用关系）。
- 不实现自动更新订阅功能（仅预留 `auto_update` 列）。
