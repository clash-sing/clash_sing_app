import 'dart:io';

import 'package:clash_sing_app/src/common/subscription_auto_updater.dart' show isProfileDue;
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
// hide isNull: drift 的表达式辅助函数与 flutter_test 匹配器同名冲突
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late AppDatabase db;
  late Directory tmpDir;
  late ProfileRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    tmpDir = await Directory.systemTemp.createTemp('profile_repo_test');
    repo = ProfileRepository(
      db: db,
      pathOf: (id) async => p.join(tmpDir.path, 'profile_$id.json'),
    );
  });

  tearDown(() async {
    await db.close();
    // 清理临时目录(测试自身产物;失败不影响断言结果)
    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {}
  });

  // 造一行待插入的订阅(id/userOrder 由仓库计算,入参仅占位)
  ProfileEntry entryOf(String name) => ProfileEntry(
        id: 0,
        userOrder: 0,
        name: name,
        url: 'https://example.com/$name',
      );

  test('addProfile:自增 id、userOrder 递增,getProfiles 按 userOrder 升序', () async {
    final aId = await repo.addProfile(entry: entryOf('A'), configJson: '{"cfg":"a"}');
    final bId = await repo.addProfile(entry: entryOf('B'), configJson: '{"cfg":"b"}');
    final cId = await repo.addProfile(entry: entryOf('C'), configJson: '{"cfg":"c"}');

    expect(bId, greaterThan(aId));
    expect(cId, greaterThan(bId));

    final profiles = repo.getProfiles();
    expect(profiles.map((e) => e.name), ['A', 'B', 'C']);
    expect(profiles.map((e) => e.userOrder), [0, 1, 2]);
    // 入参字段逐列保留
    expect(profiles.first.url, 'https://example.com/A');

    // 配置文件已写到注入路径,内容一致且无 .tmp 残留(原子替换)
    for (final e in profiles) {
      final file = File(p.join(tmpDir.path, 'profile_${e.id}.json'));
      expect(await file.exists(), isTrue);
      expect(await file.readAsString(), '{"cfg":"${e.name.toLowerCase()}"}');
      expect(await File('${file.path}.tmp').exists(), isFalse);
    }
  });

  test('addProfile:首个订阅自动成为选中态,后续订阅不抢占', () async {
    final aId = await repo.addProfile(entry: entryOf('A'), configJson: '{}');
    expect(repo.selectedProfileId, aId);
    // 真实 DB 行:app_state 单行已写入选中
    final stateRow = await db.select(db.appState).getSingle();
    expect(stateRow.selectedProfileId, aId);

    await repo.addProfile(entry: entryOf('B'), configJson: '{}');
    expect(repo.selectedProfileId, aId);
  });

  test('deleteProfile:删除选中项后选中顺延、配置文件被删、行不可再查', () async {
    final aId = await repo.addProfile(entry: entryOf('A'), configJson: '{"cfg":"a"}');
    final bId = await repo.addProfile(entry: entryOf('B'), configJson: '{"cfg":"b"}');
    expect(File(p.join(tmpDir.path, 'profile_$aId.json')).existsSync(), isTrue);

    await repo.deleteProfile(aId);

    // 选中顺延到剩余首个(userOrder 最小)
    expect(repo.selectedProfileId, bId);
    // 被删订阅的配置文件已删;剩余订阅的文件保留
    expect(File(p.join(tmpDir.path, 'profile_$aId.json')).existsSync(), isFalse);
    expect(File(p.join(tmpDir.path, 'profile_$bId.json')).existsSync(), isTrue);
    // 行已不可查
    expect(repo.getProfile(aId), isNull);
    expect(repo.getProfiles().map((e) => e.name), ['B']);
  });

  test('deleteProfile:该订阅 append_rules 行被 CASCADE 清除,全局规则保留', () async {
    final aId = await repo.addProfile(entry: entryOf('A'), configJson: '{}');
    final bId = await repo.addProfile(entry: entryOf('B'), configJson: '{}');

    // 预插规则行:A 订阅 2 条、B 订阅 1 条、全局 1 条
    Future<void> insertRule({int? profileId, required String value}) async {
      await db.into(db.appendRules).insert(
            AppendRulesCompanion.insert(
              profileId: Value(profileId),
              position: 0,
              target: 'direct',
              ruleType: 'domain',
              value: value,
            ),
          );
    }

    await insertRule(profileId: aId, value: 'a1.example.com');
    await insertRule(profileId: aId, value: 'a2.example.com');
    await insertRule(profileId: bId, value: 'b1.example.com');
    await insertRule(value: 'global.example.com');

    await repo.deleteProfile(aId);

    final rules = await db.select(db.appendRules).get();
    expect(
      rules.map((r) => r.value).toSet(),
      {'b1.example.com', 'global.example.com'},
    );
  });

  test('deleteProfile:删除最后一个订阅后选中态为空', () async {
    final aId = await repo.addProfile(entry: entryOf('A'), configJson: '{}');
    await repo.deleteProfile(aId);

    expect(repo.selectedProfileId, isNull);
    expect(repo.getProfiles(), isEmpty);
    // app_state 行存在但选中列为 NULL
    final stateRow = await db.select(db.appState).getSingle();
    expect(stateRow.selectedProfileId, isNull);
  });

  test('updateProfile:整行更新并原子重写配置文件', () async {
    final aId = await repo.addProfile(entry: entryOf('A'), configJson: '{"cfg":"v1"}');

    await repo.updateProfile(
      repo.getProfile(aId)!.copyWith(name: 'A2', userAgent: const Value('custom-ua')),
      configJson: '{"cfg":"v2"}',
    );

    final row = repo.getProfile(aId)!;
    expect(row.name, 'A2');
    expect(row.userAgent, 'custom-ua');
    expect(
      await File(p.join(tmpDir.path, 'profile_$aId.json')).readAsString(),
      '{"cfg":"v2"}',
    );
    // 原子替换:无 .tmp 残留
    expect(File(p.join(tmpDir.path, 'profile_$aId.json.tmp')).existsSync(), isFalse);
  });

  test('updateProfile:不传 configJson 时不改配置文件', () async {
    final aId = await repo.addProfile(entry: entryOf('A'), configJson: '{"cfg":"v1"}');
    await repo.updateProfile(repo.getProfile(aId)!.copyWith(name: '改名'));

    expect(
      await File(p.join(tmpDir.path, 'profile_$aId.json')).readAsString(),
      '{"cfg":"v1"}',
    );
    expect(repo.getProfile(aId)!.name, '改名');
  });

  test('updateProfile:写配置文件失败时行也保持原样,仍算到期;恢复后再更新一次就好', () async {
    final now = DateTime(2026, 11, 11, 12);
    final old = now.subtract(const Duration(hours: 2));
    final id = await repo.addProfile(
      entry: entryOf('A').copyWith(
        autoUpdateInterval: const Value(60),
        lastUpdated: Value(old),
        outboundsCount: const Value(1),
        totalBytes: const Value(100),
      ),
      configJson: '{"cfg":"v1"}',
    );
    final before = repo.getProfile(id)!;
    final updated = before.copyWith(
      lastUpdated: Value(now),
      outboundsCount: const Value(2),
      totalBytes: const Value(200),
    );
    final file = File(p.join(tmpDir.path, 'profile_$id.json'));
    // 临时文件的位置上放一个目录:写不进去
    final blocker = await Directory('${file.path}.tmp').create();

    await expectLater(repo.updateProfile(updated, configJson: '{"cfg":"v2"}'), throwsA(isA<FileSystemException>()));
    expect((await db.select(db.profiles).getSingle()).lastUpdated, old, reason: '数据库里的时间仍是旧的');
    expect(await db.select(db.profiles).getSingle(), before);
    expect(repo.getProfile(id), before);
    expect(isProfileDue(repo.getProfile(id)!, now), isTrue);
    expect(await file.readAsString(), '{"cfg":"v1"}');

    await blocker.delete();
    await repo.updateProfile(updated, configJson: '{"cfg":"v2"}');
    expect(await db.select(db.profiles).getSingle(), updated);
    expect(repo.getProfile(id), updated);
    expect(isProfileDue(repo.getProfile(id)!, now), isFalse);
    expect(await file.readAsString(), '{"cfg":"v2"}');
  });

  test('updateProfile:写行失败时配置文件也保持原样', () async {
    final id = await repo.addProfile(entry: entryOf('A'), configJson: '{"cfg":"v1"}');
    await db.customStatement(
      "CREATE TRIGGER reject_update BEFORE UPDATE ON profiles BEGIN SELECT RAISE(ABORT, 'rejected'); END",
    );

    await expectLater(
      repo.updateProfile(repo.getProfile(id)!.copyWith(name: 'A2'), configJson: '{"cfg":"v2"}'),
      throwsA(anything),
    );
    expect(repo.getProfile(id)!.name, 'A');
    expect(await File(p.join(tmpDir.path, 'profile_$id.json')).readAsString(), '{"cfg":"v1"}');
  });

  test('updateProfile:null 列写回,清除按订阅个性化', () async {
    final aId = await repo.addProfile(entry: entryOf('A'), configJson: '{}');
    await repo.updateProfile(
      repo.getProfile(aId)!.copyWith(userAgent: const Value('ua-1')),
    );
    expect(repo.getProfile(aId)!.userAgent, 'ua-1');

    // 显式传 null = 清除自定义 → 回退全局
    await repo.updateProfile(
      repo.getProfile(aId)!.copyWith(userAgent: const Value(null)),
    );
    expect(repo.getProfile(aId)!.userAgent, isNull);
  });

  test('reorderProfiles:按传入顺序重写 userOrder 为索引', () async {
    await repo.addProfile(entry: entryOf('A'), configJson: '{}');
    await repo.addProfile(entry: entryOf('B'), configJson: '{}');
    await repo.addProfile(entry: entryOf('C'), configJson: '{}');

    final profiles = repo.getProfiles();
    await repo.reorderProfiles([profiles[2], profiles[0], profiles[1]]);

    final reordered = repo.getProfiles();
    expect(reordered.map((e) => e.name), ['C', 'A', 'B']);
    expect(reordered.map((e) => e.userOrder), [0, 1, 2]);
  });

  test('selectProfile:切换选中态并落 app_state 行', () async {
    final aId = await repo.addProfile(entry: entryOf('A'), configJson: '{}');
    final bId = await repo.addProfile(entry: entryOf('B'), configJson: '{}');

    await repo.selectProfile(bId);
    expect(repo.selectedProfileId, bId);
    expect((await db.select(db.appState).getSingle()).selectedProfileId, bId);

    await repo.selectProfile(aId);
    expect(repo.selectedProfileId, aId);
  });

  test('无 app_state 行时 selectedProfileId 为 null', () async {
    // 经公开初始化入口确定性等待首次缓存加载完成
    await repo.ready;
    expect(repo.selectedProfileId, isNull);
    expect(repo.getProfiles(), isEmpty);
  });

  test('addProfile 文件写失败:行仍可见,可经 updateProfile 修复文件', () async {
    // 注入首次派生路径即抛错的 pathOf,模拟磁盘写入失败
    var failNextWrite = true;
    final flakyRepo = ProfileRepository(
      db: db,
      pathOf: (id) async {
        if (failNextWrite) throw FileSystemException('磁盘写入失败');
        return p.join(tmpDir.path, 'profile_$id.json');
      },
    );

    await expectLater(
      flakyRepo.addProfile(entry: entryOf('A'), configJson: '{}'),
      throwsA(isA<FileSystemException>()),
    );

    // 行已提交且经同步读可见(缓存与 DB 不脱节)
    expect(flakyRepo.getProfiles().map((e) => e.name), ['A']);
    final aId = flakyRepo.getProfiles().single.id;

    // 故障恢复后,经 updateProfile 重写配置文件即可修复
    failNextWrite = false;
    await flakyRepo.updateProfile(
      flakyRepo.getProfile(aId)!,
      configJson: '{"cfg":"fixed"}',
    );
    final file = File(p.join(tmpDir.path, 'profile_$aId.json'));
    expect(await file.exists(), isTrue);
    expect(await file.readAsString(), '{"cfg":"fixed"}');
  });
}
