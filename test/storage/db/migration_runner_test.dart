import 'dart:convert';

import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/legacy_migrator.dart';
import 'package:clash_sing_app/src/storage/db/migration_runner.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:drift/native.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late MemoryStorage legacyRules;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    SettingsStorage.mockInit(); // lastRunVersion 标记读写走 MemoryStorage
    CoreStorage.mockInit(); // v1 步骤内 apply 会写交接键,避免碰真实 MMKV
    legacyRules = MemoryStorage();
  });

  tearDown(() async {
    await db.close();
  });

  /// 构造与默认注册表同语义的 v1 步骤,但存储注入 MemoryStorage(不碰 MMKV)。
  MigrationStep buildV1Step() => MigrationStep(
        sinceBuild: kV1MigrationBuild,
        run: (db) => LegacyMigrator(
          profileStorage: MemoryStorage(),
          ruleStorage: legacyRules,
        ).apply(db),
      );

  /// 伪造旧规则存储仍有数据(一条 direct 规则)。
  void seedLegacyRule() => legacyRules.setString(
        'append_rule_1',
        jsonEncode({'index': 1, 'name': 'domain', 'value': 'a.com', 'target': 'direct'}),
      );

  test('默认注册表:本版仅 v1 一项,sinceBuild 冻结为 83', () {
    expect(kV1MigrationBuild, 83);
    expect(kMigrationSteps, hasLength(1));
    expect(kMigrationSteps.first.sinceBuild, kV1MigrationBuild);
  });

  test('last==null:执行 sinceBuild=83 的 v1 步骤,全部成功后标记写 currentBuild', () async {
    seedLegacyRule();
    await migrateIfNeeded(db: db, currentBuild: 90, steps: [buildV1Step()]);

    // v1 已执行:旧规则迁入 DB
    final rules = await db.select(db.appendRules).get();
    expect(rules, hasLength(1));
    expect(rules.single.ruleType, 'domain');
    expect(rules.single.value, 'a.com');
    expect(rules.single.target, 'direct');
    expect(rules.single.profileId, isNull);
    // 标记写 max(null ?? 0, 90)
    expect(SettingsStorage().lastRunVersion, 90);
  });

  test('last==83、currentBuild==90:v1 不再执行(旧数据残留不覆盖),标记仍推进到 90', () async {
    SettingsStorage().lastRunVersion = kV1MigrationBuild;
    seedLegacyRule(); // 伪造旧存储仍残留数据
    await migrateIfNeeded(db: db, currentBuild: 90, steps: [buildV1Step()]);

    // 步骤未执行:DB 无变化,残留旧数据没有再写入
    expect(await db.select(db.appendRules).get(), isEmpty);
    // 标记推进为 max(83, 90) = 90
    expect(SettingsStorage().lastRunVersion, 90);
  });

  test('last 高于 currentBuild(降级安装):不执行也不回退标记', () async {
    SettingsStorage().lastRunVersion = 95;
    seedLegacyRule();
    await migrateIfNeeded(db: db, currentBuild: 90, steps: [buildV1Step()]);

    expect(await db.select(db.appendRules).get(), isEmpty);
    expect(SettingsStorage().lastRunVersion, 95);
  });

  test('步骤抛错:异常上抛给调用方,标记不写', () async {
    seedLegacyRule();
    final failing = MigrationStep(
      sinceBuild: kV1MigrationBuild,
      run: (_) async => throw StateError('迁移失败'),
    );

    await expectLater(
      migrateIfNeeded(db: db, currentBuild: 90, steps: [failing]),
      throwsStateError,
    );
    // 标记未写:下次启动会重跑该步骤
    expect(SettingsStorage().lastRunVersion, isNull);
  });
}
