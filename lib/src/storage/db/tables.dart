import 'package:drift/drift.dart';

/// 订阅表:每条订阅一行,按订阅个性化设置以可空列内嵌(null = 未自定义,回退全局设置)。
@DataClassName('ProfileEntry')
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
  IntColumn get expireAt => integer().nullable()(); // epoch 秒
  // 按订阅个性化（可空 = 未自定义 → 回退全局设置）
  TextColumn get userAgent => text().nullable()();
  TextColumn get testUrl => text().nullable()();
  BoolColumn get allowInsecure => boolean().nullable()(); // null = 跟随全局
  BoolColumn get autoUpdate => boolean().nullable()(); // 预留
  IntColumn get autoUpdateInterval => integer().nullable()(); // 预留
  // 订阅主页链接（响应头 profile-web-page-url；2026-11-09 勘误补列，
  // 迁移承接旧模型 typed.webPageUrl）。null = 无主页（本地文件订阅）。
  TextColumn get webPageUrl => text().nullable()();
}

/// 追加规则表:profileId 为 null 表示全局规则,否则归属对应订阅。
@TableIndex(name: 'append_rules_profile_id_index', columns: {#profileId})
@DataClassName('AppendRuleEntry')
class AppendRules extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId => integer()
      .nullable()
      .references(Profiles, #id, onDelete: KeyAction.cascade)(); // null = 全局规则
  IntColumn get position => integer()();
  TextColumn get target => text()(); // direct / reject / match
  TextColumn get ruleType => text()(); // domain / ip_cidr / ...
  TextColumn get value => text()();
}

/// 应用状态表:单行表,id 恒为 1。
@DataClassName('AppStateEntry')
class AppState extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  IntColumn get selectedProfileId => integer()
      .nullable()
      .references(Profiles, #id, onDelete: KeyAction.setNull)();
}
