import 'package:clash_sing_app/src/storage/db/db.dart';
// hide isNull: drift 的表达式辅助函数与 flutter_test 匹配器同名冲突
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('profiles 表可插入并读回订阅行', () async {
    final id = await db.into(db.profiles).insert(
          ProfilesCompanion.insert(
            userOrder: 0,
            name: '测试订阅',
            url: 'https://example.com/sub',
          ),
        );

    final entry = await db.select(db.profiles).getSingle();

    expect(entry.id, id);
    expect(entry.userOrder, 0);
    expect(entry.name, '测试订阅');
    expect(entry.url, 'https://example.com/sub');
    // 未提供的可空列应为 null(按订阅个性化未自定义 → 回退全局)
    expect(entry.lastUpdated, isNull);
    expect(entry.userAgent, isNull);
    expect(entry.allowInsecure, isNull);
  });

  test('数据库打开后外键约束已开启', () async {
    final rows = await db.customSelect('PRAGMA foreign_keys').get();

    expect(rows.single.read<int>('foreign_keys'), 1);
  });

  test('append_rules 与 app_state 表可正常读写', () async {
    final profileId = await db.into(db.profiles).insert(
          ProfilesCompanion.insert(
            userOrder: 0,
            name: '测试订阅',
            url: 'https://example.com/sub',
          ),
        );

    final ruleId = await db.into(db.appendRules).insert(
          AppendRulesCompanion.insert(
            profileId: Value(profileId),
            position: 0,
            target: 'direct',
            ruleType: 'domain',
            value: 'example.com',
          ),
        );
    // profileId 缺省 = 全局规则
    final globalRuleId = await db.into(db.appendRules).insert(
          AppendRulesCompanion.insert(
            position: 1,
            target: 'reject',
            ruleType: 'domain',
            value: 'ads.example.com',
          ),
        );

    final stateId = await db.into(db.appState).insert(
          AppStateCompanion.insert(selectedProfileId: Value(profileId)),
        );

    expect(ruleId, greaterThan(0));
    expect(globalRuleId, greaterThan(0));
    // 单行表:id 未提供时默认 1
    expect(stateId, 1);

    final state = await db.select(db.appState).getSingle();
    expect(state.selectedProfileId, profileId);

    final rules =
        await (db.select(db.appendRules)..where((t) => t.profileId.isNull()))
            .get();
    expect(rules, hasLength(1));
    expect(rules.single.value, 'ads.example.com');
  });

  test('删除订阅时级联清除其规则且选中态置空', () async {
    final profileId = await db.into(db.profiles).insert(
          ProfilesCompanion.insert(
            userOrder: 0,
            name: '测试订阅',
            url: 'https://example.com/sub',
          ),
        );
    await db.into(db.appendRules).insert(
          AppendRulesCompanion.insert(
            profileId: Value(profileId),
            position: 0,
            target: 'direct',
            ruleType: 'domain',
            value: 'example.com',
          ),
        );
    await db.into(db.appendRules).insert(
          AppendRulesCompanion.insert(
            position: 1,
            target: 'reject',
            ruleType: 'domain',
            value: 'ads.example.com',
          ),
        );
    await db.into(db.appState).insert(
          AppStateCompanion.insert(selectedProfileId: Value(profileId)),
        );

    await (db.delete(db.profiles)..where((t) => t.id.equals(profileId))).go();

    // 该订阅的规则被 CASCADE 清除,全局规则保留
    final rules = await db.select(db.appendRules).get();
    expect(rules, hasLength(1));
    expect(rules.single.profileId, isNull);
    // 选中态被 SET NULL
    final state = await db.select(db.appState).getSingle();
    expect(state.selectedProfileId, isNull);
  });
}
