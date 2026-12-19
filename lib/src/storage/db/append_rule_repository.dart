import 'dart:math' show max;

import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:drift/drift.dart';

import 'db.dart';

/// 附加规则仓库:append_rules 表统一操作,全局层(profileId = NULL)与
/// 每订阅层(profileId = 订阅 id)两个独立 position 域。
///
/// 读方法([globalRules] / [rulesOf] / [effectiveRules])为同步——基于内存
/// 缓存:构造时异步加载一次([ready] 可确定性 await 其完成),且每个变更方法
/// 完成后必定刷新,因此「await 过 [ready] 或任一变更方法后」同步读即为最新
/// 数据(与 ProfileRepository 同款模式)。缓存加载为单查询全量行,按
/// 「订阅层在前(profileId 升序)、全局层在后,层内 position 升序」排序,
/// 故 [effectiveRules] 的「订阅规则在前、全局在后」顺序由加载顺序直接保证,
/// 无需两次查询再拼接。
///
/// 写方法直接落 [AppDatabase](测试注入 `NativeDatabase.memory()`):
/// - [add]:position = 该层(同一 profileId 域,各层互相独立)现有最大 +1;
/// - [delete]:删后同层剩余行按原顺序重排为 0..n-1,他层不动。
class AppendRuleRepository {
  AppendRuleRepository({AppDatabase? db}) : _db = db ?? AppDatabase.instance {
    // 构造即触发首次缓存加载(不阻塞构造);变更方法会先等它完成再动库
    _initialLoad = _reload();
  }

  final AppDatabase _db;

  /// 构造触发的首次缓存加载;所有变更方法先 await 它,避免与初始加载交错。
  late final Future<void> _initialLoad;

  /// 初始化入口:构造触发的首次缓存加载的 future。
  /// 启动链 await 它即可确定性保证后续同步读已就绪。
  Future<void> get ready => _initialLoad;

  /// 附加规则合法 target 取值(与 AppendRuleTarget 枚举一一对应);
  /// 另外还可以是 `match:<组名>`,见 [ruleTargetGroup]。
  static const Set<String> validTargets = {'direct', 'reject', 'match'};

  static void _checkTarget(String target) {
    if (!validTargets.contains(target) && ruleTargetGroup(target) == null) {
      throw ArgumentError.value(target, 'target', '只允许 direct/reject/match/match:<组名>');
    }
  }

  /// 内存缓存:全部规则行,按「订阅层在前(profileId 升序)、全局层在后,
  /// 层内 position 升序」排序——三个同步读的顺序均由它直接导出。
  List<AppendRuleEntry> _rulesCache = const [];

  // ---------------- 同步读(内存缓存) ----------------

  /// 全局层规则(profileId IS NULL),position 升序。
  List<AppendRuleEntry> globalRules() =>
      _rulesCache.where((e) => e.profileId == null).toList();

  /// 指定订阅层规则,position 升序。
  List<AppendRuleEntry> rulesOf(int profileId) =>
      _rulesCache.where((e) => e.profileId == profileId).toList();

  /// 某订阅生效规则 = 本订阅层规则 + 全局层规则(单查询语义:
  /// profileId IS NULL OR profileId = ?),顺序:订阅规则在前、全局在后,
  /// 层内各自 position 升序。
  List<AppendRuleEntry> effectiveRules(int profileId) => _rulesCache
      .where((e) => e.profileId == profileId || e.profileId == null)
      .toList();

  // ---------------- 变更(先落库,后刷新缓存) ----------------

  /// 追加一条规则并返回落库后的完整行。
  ///
  /// - [profileId] 为 null 表示全局层;position = 该层现有最大 +1(空层为 0),
  ///   NULL 域与各订阅域互相独立;
  /// - [target] 只允许 'direct' / 'reject' / 'match' / 'match:<组名>',越界即抛 ArgumentError;
  /// - [value] 落 text 列:String 原样,其余类型 toString。
  Future<AppendRuleEntry> add({
    int? profileId,
    required String target,
    required String ruleType,
    required dynamic value,
  }) async {
    _checkTarget(target);
    await _initialLoad;
    final layer = _rulesCache.where((e) => e.profileId == profileId);
    final nextPosition =
        layer.isEmpty ? 0 : layer.map((e) => e.position).reduce(max) + 1;
    final valueText = value is String ? value : value.toString();
    final id = await _db.into(_db.appendRules).insert(
          AppendRulesCompanion.insert(
            profileId: Value(profileId),
            position: nextPosition,
            target: target,
            ruleType: ruleType,
            value: valueText,
          ),
        );
    await _reload();
    // 返回 DB 回读的行(经 reload 缓存),非入参回声
    return _rulesCache.firstWhere((e) => e.id == id);
  }

  /// 按 id 批量删除规则;删除后受影响层的剩余行按原顺序重排为 0..n-1,
  /// 未涉及层(position 空洞也)原样保留。
  Future<void> delete(List<int> ids) async {
    await _initialLoad;
    await _db.transaction(() async {
      // 删前行还在缓存里才能确定层归属(删后无从查起);ids 均不存在则无事可做
      final affectedLayers = _rulesCache
          .where((e) => ids.contains(e.id))
          .map((e) => e.profileId)
          .toSet();
      if (affectedLayers.isEmpty) return;
      await (_db.delete(_db.appendRules)..where((t) => t.id.isIn(ids))).go();
      // 逐个受影响层重排:剩余行按现有 position 升序压为 0..n-1
      for (final layer in affectedLayers) {
        final remaining = await (_db.select(_db.appendRules)
              ..where((t) =>
                  layer == null ? t.profileId.isNull() : t.profileId.equals(layer))
              ..orderBy([(t) => OrderingTerm.asc(t.position)]))
            .get();
        await _db.batch((batch) {
          for (var i = 0; i < remaining.length; i++) {
            batch.update(
              _db.appendRules,
              AppendRulesCompanion(position: Value(i)),
              where: (t) => t.id.equals(remaining[i].id),
            );
          }
        });
      }
    });
    await _reload();
  }

  /// 只改一条规则的去向;位置和别的列不动。[target] 的合法取值同 [add]。
  Future<void> updateTarget(int id, String target) async {
    _checkTarget(target);
    await _initialLoad;
    await (_db.update(_db.appendRules)..where((t) => t.id.equals(id)))
        .write(AppendRulesCompanion(target: Value(target)));
    await _reload();
  }

  // ---------------- 内部工具 ----------------

  /// 从 DB 重拉内存缓存(单查询全量行):
  /// 「profileId IS NULL」升序把订阅层(false=0)排前、全局层(true=1)排后,
  /// 同为订阅层时按 profileId 升序,层内按 position 升序。
  Future<void> _reload() async {
    final rows = await (_db.select(_db.appendRules)
          ..orderBy([
            (t) => OrderingTerm.asc(t.profileId.isNull()),
            (t) => OrderingTerm.asc(t.profileId),
            (t) => OrderingTerm.asc(t.position),
          ]))
        .get();
    _rulesCache = rows;
  }
}
