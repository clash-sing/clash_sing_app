import 'dart:convert';

import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/legacy_migrator.dart';
// hide isNull: drift 的表达式辅助函数与 flutter_test 匹配器同名冲突
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late MemoryStorage legacyProfiles;
  late MemoryStorage legacyRules;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    // 交接键 selected_profile_name 经 CoreStorage 写入,测试替换为其 MemoryStorage
    CoreStorage.mockInit();
    legacyProfiles = MemoryStorage();
    legacyRules = MemoryStorage();
  });

  tearDown(() async {
    await db.close();
  });

  LegacyMigrator buildMigrator() => LegacyMigrator(
        profileStorage: legacyProfiles,
        ruleStorage: legacyRules,
      );

  /// 造一份旧版 Profile.toJson 形状的 JSON 串(字段名与旧模型 toJson 键一致)。
  String legacyProfileJson({
    required int id,
    required int order,
    required String name,
    int? outboundsCount,
    // 取整秒对齐:drift 以 epoch 秒存 DateTime,毫秒尾数会在回读时丢失
    int lastUpdated = 1730000000000,
    int? autoUpdateInterval,
    String? subscribeUrl,
    String? webPageUrl,
    Map<String, Object?>? userInfo,
  }) =>
      jsonEncode({
        'id': id,
        'order': order,
        'name': name,
        'outboundsCount': outboundsCount,
        'typed': {
          'type': 'remote',
          'path': '/data/profiles/profile_$id.json',
          'lastUpdated': lastUpdated,
          'autoUpdateInterval': autoUpdateInterval,
          'subscribeUrl': subscribeUrl,
          'webPageUrl': webPageUrl,
        },
        'userInfo': userInfo,
      });

  /// 造一份旧版 AppendRule.toJson 形状的 JSON 串。
  String legacyRuleJson({
    required int index,
    required String name,
    required Object value,
    required String target,
  }) =>
      jsonEncode({'index': index, 'name': name, 'value': value, 'target': target});

  test('apply:2 个 profile(含 userInfo/typed)逐列迁移保号,规则按旧列表顺序 0..n,选中态与交接键写入', () async {
    legacyProfiles.setString('profile_1', legacyProfileJson(
      id: 1,
      order: 0,
      name: 'A',
      subscribeUrl: 'https://a.example.com/sub',
      webPageUrl: 'https://a.example.com',
    ));
    legacyProfiles.setString('profile_2', legacyProfileJson(
      id: 2,
      order: 1,
      name: 'B',
      outboundsCount: 7,
      lastUpdated: 1730000100000,
      autoUpdateInterval: 120,
      subscribeUrl: 'https://b.example.com/sub',
      webPageUrl: 'https://b.example.com',
      userInfo: {'upload': 111, 'download': 222, 'total': 333, 'expire': 1730000000},
    ));
    legacyProfiles.setInt('selected_profile_id', 2);
    // 故意乱序写入键,验证规则按 index(而非键枚举顺序)重排 position
    legacyRules.setString('append_rule_5', legacyRuleJson(index: 5, name: 'domain_suffix', value: 'b.cn', target: 'match'));
    legacyRules.setString('append_rule_1', legacyRuleJson(index: 1, name: 'domain', value: 'a.com', target: 'direct'));
    legacyRules.setString('append_rule_2', legacyRuleJson(index: 2, name: 'ip_cidr', value: '10.0.0.0/8', target: 'reject'));

    final migrator = buildMigrator();
    expect(migrator.hasData, isTrue);
    await migrator.apply(db);

    final profiles = await (db.select(db.profiles)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    expect(profiles, hasLength(2));

    // profile 1:无 userInfo、无 autoUpdateInterval → 用量列与个性化列全 NULL
    final a = profiles.firstWhere((e) => e.id == 1);
    expect(a.userOrder, 0);
    expect(a.name, 'A');
    expect(a.url, 'https://a.example.com/sub');
    // 旧 typed.webPageUrl 承接到新列 webPageUrl
    expect(a.webPageUrl, 'https://a.example.com');
    expect(a.lastUpdated, DateTime.fromMillisecondsSinceEpoch(1730000000000));
    expect(a.outboundsCount, isNull);
    expect(a.uploadBytes, isNull);
    expect(a.downloadBytes, isNull);
    expect(a.totalBytes, isNull);
    expect(a.expireAt, isNull);
    expect(a.userAgent, isNull);
    expect(a.testUrl, isNull);
    expect(a.allowInsecure, isNull);
    expect(a.autoUpdate, isNull);
    expect(a.autoUpdateInterval, isNull);

    // profile 2:typed/userInfo 各列逐列承接,保号入库
    final b = profiles.firstWhere((e) => e.id == 2);
    expect(b.userOrder, 1);
    expect(b.name, 'B');
    expect(b.url, 'https://b.example.com/sub');
    expect(b.webPageUrl, 'https://b.example.com');
    expect(b.lastUpdated, DateTime.fromMillisecondsSinceEpoch(1730000100000));
    expect(b.outboundsCount, 7);
    expect(b.uploadBytes, 111);
    expect(b.downloadBytes, 222);
    expect(b.totalBytes, 333);
    expect(b.expireAt, 1730000000);
    expect(b.autoUpdateInterval, 120);
    expect(b.userAgent, isNull);
    expect(b.testUrl, isNull);
    expect(b.allowInsecure, isNull);
    expect(b.autoUpdate, isNull);

    // 规则:全局层(profileId = NULL),position 按旧 index 升序重排为 0..2
    final rules = await (db.select(db.appendRules)
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();
    expect(rules, hasLength(3));
    expect(rules.map((e) => e.profileId), everyElement(isNull));
    expect(rules[0].position, 0);
    expect(rules[0].ruleType, 'domain');
    expect(rules[0].value, 'a.com');
    expect(rules[0].target, 'direct');
    expect(rules[1].position, 1);
    expect(rules[1].ruleType, 'ip_cidr');
    expect(rules[1].value, '10.0.0.0/8');
    expect(rules[1].target, 'reject');
    expect(rules[2].position, 2);
    expect(rules[2].ruleType, 'domain_suffix');
    expect(rules[2].value, 'b.cn');
    expect(rules[2].target, 'match');

    // 选中态:旧 selected_profile_id → app_state 单行
    final state = await db.select(db.appState).getSingle();
    expect(state.id, 1);
    expect(state.selectedProfileId, 2);

    // 迁移末尾已写交接键 = 选中订阅名
    expect(CoreStorage.storage.getString('selected_profile_name'), 'B');
  });

  test('apply:webPageUrl 空串归一为 null(与 cubits 写入口径一致)', () async {
    // 旧本地文件订阅的 typed.webPageUrl 很可能是空串(fetch 对 file URI
    // 回退 host = '');若原样迁移,UI 的非 null 判定会渲染空链接、
    // 点按 launchUrl(Uri.parse('')) 报错——须与写入路径同口径归一
    legacyProfiles.setString('profile_1', legacyProfileJson(
      id: 1,
      order: 0,
      name: '空串主页',
      webPageUrl: '',
    ));
    legacyProfiles.setString('profile_2', legacyProfileJson(
      id: 2,
      order: 1,
      name: '有主页',
      webPageUrl: 'https://panel.example.com',
    ));

    await buildMigrator().apply(db);

    final profiles = await (db.select(db.profiles)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();
    expect(profiles.firstWhere((e) => e.id == 1).webPageUrl, isNull);
    expect(
      profiles.firstWhere((e) => e.id == 2).webPageUrl,
      'https://panel.example.com',
    );
  });

  test('apply:无选中订阅时不写 app_state,交接键被删', () async {
    CoreStorage.storage.setString('selected_profile_name', '旧版本残留');
    legacyProfiles.setString('profile_1', legacyProfileJson(id: 1, order: 0, name: 'A'));

    await buildMigrator().apply(db);

    expect(await db.select(db.profiles).get(), hasLength(1));
    expect(await db.select(db.appState).getSingleOrNull(), isNull);
    expect(CoreStorage.storage.getString('selected_profile_name'), isNull);
    // 旧 JSON 缺 webPageUrl 键 → 新列 NULL
    expect((await db.select(db.profiles).getSingle()).webPageUrl, isNull);
  });

  test('apply:损坏 JSON 条目与未知 target 跳过不炸,合法条目正常迁移', () async {
    legacyProfiles.setString('profile_1', legacyProfileJson(id: 1, order: 0, name: 'A'));
    legacyProfiles.setString('profile_2', '{broken json'); // 损坏 profile JSON
    legacyProfiles.setString('profile_3', jsonEncode({'id': 3})); // 缺必填字段的 profile
    legacyProfiles.setInt('selected_profile_id', 2); // 选中指向被跳过的损坏订阅
    legacyRules.setString('append_rule_1', legacyRuleJson(index: 1, name: 'domain', value: 'a.com', target: 'direct'));
    legacyRules.setString('append_rule_2', 'not-json'); // 损坏规则 JSON
    legacyRules.setString('append_rule_3', legacyRuleJson(index: 3, name: 'domain', value: 'x.com', target: 'bogus')); // 未知 target
    legacyRules.setString('append_rule_4', legacyRuleJson(index: 4, name: 'ip_cidr', value: '10.0.0.0/8', target: 'reject'));

    await buildMigrator().apply(db); // 不抛

    // 仅合法 profile 入库
    final profiles = await db.select(db.profiles).get();
    expect(profiles.map((e) => e.id), [1]);

    // 仅合法且 target 已知的规则入库,跳过者不占 position
    final rules = await (db.select(db.appendRules)
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();
    expect(rules, hasLength(2));
    expect(rules.map((e) => e.position), [0, 1]);
    expect(rules[0].ruleType, 'domain');
    expect(rules[0].value, 'a.com');
    expect(rules[1].ruleType, 'ip_cidr');

    // 选中 id 未成功迁移 → 不写 app_state、交接键不残留
    expect(await db.select(db.appState).getSingleOrNull(), isNull);
    expect(CoreStorage.storage.getString('selected_profile_name'), isNull);
  });

  test('hasData:空存储(仅计数键)为 false,apply 后三表无行', () async {
    legacyProfiles.setInt('max_id', 5); // 计数键不算迁移数据
    legacyRules.setInt('rule_index', 3);

    final migrator = buildMigrator();
    expect(migrator.hasData, isFalse);
    await migrator.apply(db);

    expect(await db.select(db.profiles).get(), isEmpty);
    expect(await db.select(db.appendRules).get(), isEmpty);
    expect(await db.select(db.appState).getSingleOrNull(), isNull);
  });

  test('hasData:仅规则存储有数据亦为 true', () async {
    legacyRules.setString('append_rule_1', legacyRuleJson(index: 1, name: 'domain', value: 'a.com', target: 'direct'));
    expect(buildMigrator().hasData, isTrue);
  });

  test('重复 apply 幂等:行数据不变、规则 position 不漂移、无重复行', () async {
    legacyProfiles.setString('profile_1', legacyProfileJson(id: 1, order: 0, name: 'A'));
    legacyProfiles.setString('profile_2', legacyProfileJson(id: 2, order: 1, name: 'B'));
    legacyProfiles.setInt('selected_profile_id', 1);
    legacyRules.setString('append_rule_1', legacyRuleJson(index: 1, name: 'domain', value: 'a.com', target: 'direct'));
    legacyRules.setString('append_rule_2', legacyRuleJson(index: 2, name: 'ip_cidr', value: '10.0.0.0/8', target: 'reject'));

    Future<List<ProfileEntry>> readProfiles() => (db.select(db.profiles)
          ..orderBy([(t) => OrderingTerm.asc(t.id)]))
        .get();

    Future<List<AppendRuleEntry>> readRules() => (db.select(db.appendRules)
          ..orderBy([(t) => OrderingTerm.asc(t.position)]))
        .get();

    final migrator = buildMigrator();
    await migrator.apply(db);
    final profiles1 = await readProfiles();
    final rules1 = await readRules();
    final state1 = await db.select(db.appState).get();

    await migrator.apply(db);
    final profiles2 = await readProfiles();
    final rules2 = await readRules();
    final state2 = await db.select(db.appState).get();

    // profiles 保号 upsert:整行(含 id)完全一致
    expect(profiles2, equals(profiles1));
    // 规则不保号:除自增 id 外逐列一致,position 连续不漂移
    expect(
      rules2.map((r) => (r.profileId, r.position, r.target, r.ruleType, r.value)),
      equals(rules1.map((r) => (r.profileId, r.position, r.target, r.ruleType, r.value))),
    );
    expect(rules2, hasLength(2));
    expect(rules2.map((r) => r.position), [0, 1]);
    expect(state2, equals(state1));
    expect(CoreStorage.storage.getString('selected_profile_name'), 'A');
  });
}
