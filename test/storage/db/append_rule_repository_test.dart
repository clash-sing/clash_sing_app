// hide isNull: drift 的表达式辅助函数与 flutter_test 匹配器同名冲突
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';

void main() {
  late AppDatabase db;
  late AppendRuleRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    repo = AppendRuleRepository(db: db);
    // 经公开初始化入口确定性等待首次缓存加载完成
    await repo.ready;
  });

  tearDown(() async {
    await db.close();
  });

  // 预置一条订阅行(append_rules.profileId 外键指向 profiles)
  Future<int> seedProfile(String name) => db.into(db.profiles).insert(
        ProfilesCompanion.insert(
          userOrder: 0,
          name: name,
          url: 'https://example.com/$name',
        ),
      );

  // 经仓库向指定层追加一条规则(value 即断言用的可辨识串)
  Future<AppendRuleEntry> addRule(int? profileId, String value) =>
      repo.add(
        profileId: profileId,
        target: 'direct',
        ruleType: 'domain',
        value: value,
      );

  test('add:各层独立递增 position,入参与返回行逐列落库', () async {
    final aId = await seedProfile('A');
    final bId = await seedProfile('B');

    final g0 = await repo.add(
        profileId: null, target: 'direct', ruleType: 'domain', value: 'g0.example.com');
    final g1 = await repo.add(
        profileId: null, target: 'reject', ruleType: 'ip_cidr', value: '10.0.0.0/8');
    final a0 = await repo.add(
        profileId: aId, target: 'match', ruleType: 'domain', value: 'a0.example.com');
    final a1 =
        await repo.add(profileId: aId, target: 'direct', ruleType: 'domain', value: 'a1.example.com');
    final b0 =
        await repo.add(profileId: bId, target: 'direct', ruleType: 'domain', value: 'b0.example.com');

    // NULL 域与各订阅域互相独立:均从 0 起各自递增
    expect(g0.position, 0);
    expect(g1.position, 1);
    expect(a0.position, 0);
    expect(a1.position, 1);
    expect(b0.position, 0);

    // 直查 DB 行断言逐列一致(非缓存回声)
    final rows = await db.select(db.appendRules).get();
    expect(rows.length, 5);
    final g0Row = rows.singleWhere((r) => r.id == g0.id);
    expect(g0Row.profileId, isNull);
    expect(g0Row.position, 0);
    expect(g0Row.target, 'direct');
    expect(g0Row.ruleType, 'domain');
    expect(g0Row.value, 'g0.example.com');
    final a0Row = rows.singleWhere((r) => r.id == a0.id);
    expect(a0Row.profileId, aId);
    expect(a0Row.position, 0);
  });

  test('globalRules/rulesOf:只含本层行,层内 position 升序', () async {
    final aId = await seedProfile('A');
    final bId = await seedProfile('B');

    // 故意交错添加:过滤正确性与顺序无关乎插入次序
    await addRule(aId, 'a0');
    await addRule(null, 'g0');
    await addRule(bId, 'b0');
    await addRule(aId, 'a1');
    await addRule(null, 'g1');

    expect(repo.globalRules().map((e) => e.value), ['g0', 'g1']);
    expect(repo.rulesOf(aId).map((e) => e.value), ['a0', 'a1']);
    expect(repo.rulesOf(bId).map((e) => e.value), ['b0']);
    // 各层行数守恒:互不混入
    expect(repo.globalRules().every((e) => e.profileId == null), isTrue);
    expect(repo.rulesOf(aId).every((e) => e.profileId == aId), isTrue);

    // 直查 DB 对照:profile_id IS NULL 恰 2 行、A 层恰 2 行
    final rows = await db.select(db.appendRules).get();
    expect(rows.where((r) => r.profileId == null).length, 2);
    expect(rows.where((r) => r.profileId == aId).length, 2);
    expect(rows.where((r) => r.profileId == bId).length, 1);
  });

  test('effectiveRules:订阅规则在前、全局在后,层内 position 升序', () async {
    final aId = await seedProfile('A');
    final bId = await seedProfile('B');

    // 先加全局、后加订阅:若实现按「全局在前」或按插入序返回即会暴露
    await addRule(null, 'g0');
    await addRule(aId, 'a0');
    await addRule(null, 'g1');
    await addRule(aId, 'a1');

    expect(repo.effectiveRules(aId).map((e) => e.value),
        ['a0', 'a1', 'g0', 'g1']);
    // 他订阅(B)的规则绝不混入
    expect(repo.effectiveRules(aId).every((e) => e.profileId == null || e.profileId == aId), isTrue);
    // 无订阅规则的订阅:只剩全局层
    expect(repo.effectiveRules(bId).map((e) => e.value), ['g0', 'g1']);
    // 不存在的订阅 id 同样只有全局层
    expect(repo.effectiveRules(9999).map((e) => e.value), ['g0', 'g1']);
  });

  test('delete:同层重排为 0..n-1,他层(含 position 空洞)不受影响', () async {
    final aId = await seedProfile('A');
    final bId = await seedProfile('B');

    // 直接向 DB 预置带 position 空洞的他层行(全局 1、3;B 层 5、7)——
    // 若实现误重排他层,空洞会被抹平而被此断言捕获
    Future<void> seedGapRow(int? pid, int pos, String v) =>
        db.into(db.appendRules).insert(
          AppendRulesCompanion.insert(
            profileId: Value(pid),
            position: pos,
            target: 'direct',
            ruleType: 'domain',
            value: v,
          ),
        );
    await seedGapRow(null, 1, 'g-pos1');
    await seedGapRow(null, 3, 'g-pos3');
    await seedGapRow(bId, 5, 'b-pos5');
    await seedGapRow(bId, 7, 'b-pos7');

    // 预置行先于仓库构造存在:新实例的首次加载应读入它们
    final repo2 = AppendRuleRepository(db: db);
    await repo2.ready;
    expect(repo2.globalRules().map((e) => e.position), [1, 3]);
    expect(repo2.rulesOf(bId).map((e) => e.position), [5, 7]);

    // A 层经 add 递增 0..3,删中间两条(位置 1 与 3)
    final aRows = <AppendRuleEntry>[];
    for (var i = 0; i < 4; i++) {
      aRows.add(await repo2.add(profileId: aId, target: 'direct', ruleType: 'domain', value: 'a$i'));
    }
    await repo2.delete([aRows[1].id, aRows[3].id]);

    // 同层:剩余两行按原顺序压缩为 0..1
    expect(repo2.rulesOf(aId).map((e) => e.value), ['a0', 'a2']);
    expect(repo2.rulesOf(aId).map((e) => e.position), [0, 1]);
    // 他层:空洞原样保留 = 未被重排
    expect(repo2.globalRules().map((e) => e.position), [1, 3]);
    expect(repo2.rulesOf(bId).map((e) => e.position), [5, 7]);

    // 直查 DB:物理行确实已重排、他层未动
    final rows = await db.select(db.appendRules).get();
    expect(rows.where((r) => r.id == aRows[1].id || r.id == aRows[3].id), isEmpty);
    final aDb = rows.where((r) => r.profileId == aId).toList()
      ..sort((x, y) => x.position.compareTo(y.position));
    expect(aDb.map((r) => r.value), ['a0', 'a2']);
    expect(aDb.map((r) => r.position), [0, 1]);
    expect(rows.where((r) => r.profileId == null).map((r) => r.position).toSet(), {1, 3});
    expect(rows.where((r) => r.profileId == bId).map((r) => r.position).toSet(), {5, 7});
  });

  test('delete:层内全删后再 add 从 0 重新计数', () async {
    final aId = await seedProfile('A');
    final r0 = await addRule(aId, 'a0');
    final r1 = await addRule(aId, 'a1');

    await repo.delete([r0.id, r1.id]);
    expect(repo.rulesOf(aId), isEmpty);

    final again = await addRule(aId, 'a-new');
    expect(again.position, 0);
    expect(repo.rulesOf(aId).map((e) => e.value), ['a-new']);
    // 直查 DB:旧行确已删除
    final rows = await db.select(db.appendRules).get();
    expect(rows.map((r) => r.id), [again.id]);
  });

  test('updateTarget:只改去向,位置和别的列不动;不合法的去向抛错', () async {
    final r0 = await addRule(null, 'g0');
    final r1 = await addRule(null, 'g1');

    await repo.updateTarget(r1.id, 'reject');

    final rules = repo.globalRules();
    expect(rules.map((e) => e.value), ['g0', 'g1']);
    expect(rules.map((e) => e.target), ['direct', 'reject']);
    expect(rules[1].position, r1.position);
    expect(rules[1].ruleType, 'domain');
    await expectLater(repo.updateTarget(r0.id, 'proxy'), throwsArgumentError);
  });

  test('去向可以是某个代理组(match:组名):添加、改去向都原样落库;没写组名的抛错', () async {
    final aId = await seedProfile('A');
    final added = await repo.add(profileId: aId, target: 'match:组:一', ruleType: 'domain', value: 'a.example.com');
    expect(added.target, 'match:组:一');

    await repo.updateTarget(added.id, 'match:group-b');
    expect(repo.rulesOf(aId).single.target, 'match:group-b');

    await expectLater(repo.updateTarget(added.id, 'match:'), throwsArgumentError);
    await expectLater(
      repo.add(profileId: aId, target: 'match:', ruleType: 'domain', value: 'b.example.com'),
      throwsArgumentError,
    );
  });

  test('空库:ready 后各同步读返回空列表', () async {
    expect(repo.globalRules(), isEmpty);
    expect(repo.rulesOf(1), isEmpty);
    expect(repo.effectiveRules(1), isEmpty);
  });
}
