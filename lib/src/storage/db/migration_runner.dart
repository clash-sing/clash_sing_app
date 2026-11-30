import 'dart:math' show max;

import '../settings_storage.dart';
import 'app_database.dart';
import 'legacy_migrator.dart';

/// 本特性(v1 迁移)首发的 build 号:2.2.0+83。
///
/// 发布后必须冻结,不要随新构建号修改:调大它会让已迁移用户重跑 v1
/// (旧 MMKV 数据迁移后未删除,会用升级时的快照覆盖 SQLite 中的现有数据),
/// 调小则可能让首发版本误判为"已迁移过"。新增迁移步骤请用新的常量;
/// check_release_ready.sh 会比对最近 tag 中的已发布值。
const int kV1MigrationBuild = 83;

/// 一次结构迁移步骤:[sinceBuild] 起生效的版本执行 [run]。
class MigrationStep {
  const MigrationStep({required this.sinceBuild, required this.run});

  /// 首个应执行本步骤的 build 号(严格大于上次运行版本即执行)。
  final int sinceBuild;

  /// 步骤动作;抛错视为本步骤失败,由 [migrateIfNeeded] 上抛且不写标记
  /// (下次启动重跑,步骤自身须幂等)。
  final Future<void> Function(AppDatabase db) run;
}

/// 默认步骤注册表:本版仅 v1 一项(旧 MMKV → SQLite 一次性迁移)。
///
/// 注意:LegacyMigrator 须在 run 闭包内才构造——缺省构造会实例化
/// MmkvStorage,若顶层直接构造,无 MMKV 的测试环境 import 本文件即崩。
final List<MigrationStep> kMigrationSteps = [
  MigrationStep(
    sinceBuild: kV1MigrationBuild,
    run: (db) async {
      final migrator = LegacyMigrator();
      // 旧存储无数据(全新安装)则跳过:不动 DB,也不误删交接键
      if (!migrator.hasData) return;
      await migrator.apply(db);
    },
  ),
];

/// 按版本门槛执行待迁移步骤,全部成功后推进 `last_run_version` 标记。
///
/// - 读取 `SettingsStorage().lastRunVersion`:执行所有 `sinceBuild > last`
///   (或 last == null,即首次安装/早于引入本键的版本)的步骤;
/// - 全部成功后写 `last_run_version = max(last ?? 0, currentBuild)`
///   (max 防降级安装回退标记);
/// - 任一步骤抛错:异常上抛给调用方(启动链 try/catch 兜底),标记不写,
///   下次启动重跑同一批步骤。v1 迁移按 id upsert / 规则层先清后插,重跑幂等。
Future<void> migrateIfNeeded({
  required AppDatabase db,
  required int currentBuild,
  // 注:默认值须为常量,而注册表含非 const 闭包,故以 null 占位、体内回退
  List<MigrationStep>? steps,
}) async {
  steps ??= kMigrationSteps;
  final int? last = SettingsStorage().lastRunVersion;
  final pending =
      steps.where((step) => last == null || step.sinceBuild > last).toList();
  for (final step in pending) {
    await step.run(db);
  }
  SettingsStorage().lastRunVersion = max(last ?? 0, currentBuild);
}
