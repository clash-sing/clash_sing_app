import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

import '../../utils/app_logger.dart';
import 'app_database.dart';

/// 旧版 MMKV 数据(`cs_profile` / `append-rule` 实例)一次性迁移到 SQLite。
///
/// 旧数据形状(字段名 = 已删除的旧模型 toJson 键):
/// - profile 键 `profile_<id>` → `{id, order, name, outboundsCount,
///   typed: {type, path, lastUpdated, autoUpdateInterval, subscribeUrl,
///   webPageUrl}, userInfo: {upload, download, total, expire}}`;
/// - 规则键 `append_rule_<n>` → `{index, name, value, target}`
///   (target 仅 direct/reject/match,未知值跳过)。
///
/// [apply] 直写 DB(单事务),不经 ProfileRepository/AppendRuleRepository——
/// 避开缓存交互,启动顺序(migration_runner → 仓库初始化)保证仓库在迁移
/// 之后才建缓存。逐条 try/catch:损坏条目跳过并记日志,不影响其余条目。
class LegacyMigrator {
  LegacyMigrator({KeyValueStorage? profileStorage, KeyValueStorage? ruleStorage})
      : _profileStorage = profileStorage ?? MmkvStorage('cs_profile'),
        _ruleStorage = ruleStorage ?? MmkvStorage('append-rule');

  final KeyValueStorage _profileStorage;
  final KeyValueStorage _ruleStorage;

  static const String _tag = 'LegacyMigrator';
  static const String _profilePrefix = 'profile_';
  static const String _rulePrefix = 'append_rule_';

  /// 旧选中态键:cs_profile 实例内的 `selected_profile_id`(int,无键 = 无选中)。
  static const String _selectedProfileIdKey = 'selected_profile_id';

  /// 交接键名:与插件 CoreStorage 内部常量保持一致。CoreStorage 未公开删除
  /// 能力,无选中时经同一 storage 实例 removeValue 删该键(静态 getter 直取)。
  static const String _selectedProfileNameKey = 'selected_profile_name';

  /// 合法规则 target(与 AppendRuleTarget 枚举一一对应)。
  static const Set<String> _validRuleTargets = {'direct', 'reject', 'match'};

  /// 旧存储是否持有可迁移数据(存在任一 `profile_` / `append_rule_` 前缀键)。
  ///
  /// 计数键(max_id / rule_index)与选中键不计入——仅有它们不构成可迁移数据。
  bool get hasData =>
      _profileStorage.allKeys.any((k) => k.startsWith(_profilePrefix)) ||
      _ruleStorage.allKeys.any((k) => k.startsWith(_rulePrefix));

  /// 执行迁移:单事务直写 [db],末尾同步 `selected_profile_name` 交接键。
  ///
  /// 幂等性:profile 按保号 id upsert;规则不保号,全局层(profileId = NULL)
  /// 先清后插、position 按旧列表顺序(规则 index 升序)重排为 0..n——
  /// 重复 apply 结果等价(仅规则自增 id 变化,不影响语义)。
  Future<void> apply(AppDatabase db) async {
    // id → name:迁移成功者才可用于交接键定位选中订阅名
    final migratedNames = <int, String>{};
    // 旧选中 id(事务外仍需判断交接键写删)
    int? selectedId;
    await db.transaction(() async {
      // 1) profiles:逐条解析,损坏跳过;保号 upsert
      for (final key in _profileStorage.allKeys) {
        if (!key.startsWith(_profilePrefix)) continue;
        try {
          final companion = _parseProfile(_profileStorage.getString(key));
          await db.into(db.profiles).insertOnConflictUpdate(companion);
          migratedNames[companion.id.value] = companion.name.value;
        } catch (error) {
          AppLogger.w('跳过损坏的旧订阅条目: $key', tag: _tag, error: error);
        }
      }
      // 2) append_rules:先解析收集(损坏/未知 target 跳过),按 index 排序后
      //    清空全局层重插,position = 重排后的列表顺序 0..n
      final rules = <_LegacyRule>[];
      for (final key in _ruleStorage.allKeys) {
        if (!key.startsWith(_rulePrefix)) continue;
        try {
          rules.add(_parseRule(_ruleStorage.getString(key)));
        } catch (error) {
          AppLogger.w('跳过损坏的旧规则条目: $key', tag: _tag, error: error);
        }
      }
      rules.sort((a, b) => a.index.compareTo(b.index));
      await (db.delete(db.appendRules)..where((t) => t.profileId.isNull())).go();
      for (var i = 0; i < rules.length; i++) {
        await db.into(db.appendRules).insert(
              AppendRulesCompanion.insert(
                profileId: const Value(null),
                position: i,
                target: rules[i].target,
                ruleType: rules[i].ruleType,
                value: rules[i].value,
              ),
            );
      }
      // 3) 选中态:旧 selected_profile_id → app_state 单行。
      //    仅当选中项确实迁移成功才写(指向损坏/不存在订阅时视为无选中,
      //    避免违反 app_state → profiles 外键)
      selectedId = _readSelectedId();
      if (selectedId != null && migratedNames.containsKey(selectedId)) {
        await _upsertAppState(db, selectedId!);
      }
    });
    // 4) 交接键(非 DB 数据,事务提交后写):有选中写名,无选中删键
    if (selectedId != null && migratedNames.containsKey(selectedId)) {
      CoreStorage().setSelectedProfileName(migratedNames[selectedId!]!);
    } else {
      CoreStorage.storage.removeValue(_selectedProfileNameKey);
    }
  }

  // ---------------- 旧 JSON 解析(私有 DTO,字段名 = 旧模型 toJson 键) ----------------

  /// 解析一条旧 profile JSON 为待写入行(保号)。字段类型/结构与旧模型
  /// fromJson 不符时抛 [FormatException],由调用方跳过。
  ProfilesCompanion _parseProfile(String? json) {
    final map = _decodeObject(json);
    final id = _readInt(map, 'id');
    final typed = _readObject(map, 'typed');
    final userInfo = map['userInfo'];
    if (userInfo != null && userInfo is! Map) {
      throw const FormatException('userInfo 类型错误');
    }
    return ProfilesCompanion.insert(
      id: Value(id),
      userOrder: _readInt(map, 'order'),
      name: _readString(map, 'name'),
      // url 列非空:旧 subscribeUrl 可空(本地文件订阅),缺省空串
      url: _readStringOrNull(typed, 'subscribeUrl') ?? '',
      // 订阅主页:旧 typed.webPageUrl 逐值承接,缺键/空值/空串均落 NULL
      //（空串归一与 cubits 写入口径一致,防 UI 渲染空链接）
      webPageUrl: Value(_readStringOrNull(typed, 'webPageUrl')),
      lastUpdated:
          Value(DateTime.fromMillisecondsSinceEpoch(_readInt(typed, 'lastUpdated'))),
      outboundsCount: Value(_readIntOrNull(map, 'outboundsCount')),
      uploadBytes: Value(_readIntOrNull(userInfo, 'upload')),
      downloadBytes: Value(_readIntOrNull(userInfo, 'download')),
      totalBytes: Value(_readIntOrNull(userInfo, 'total')),
      expireAt: Value(_readIntOrNull(userInfo, 'expire')),
      autoUpdateInterval: Value(_readIntOrNull(typed, 'autoUpdateInterval')),
      // 个性化列(userAgent/testUrl/allowInsecure/autoUpdate)不设值 → NULL:
      // 旧模型无此概念,迁移后回退全局设置
    );
  }

  /// 解析一条旧规则 JSON。target 未知或缺 value 抛 [FormatException](跳过)。
  _LegacyRule _parseRule(String? json) {
    final map = _decodeObject(json);
    final target = _readString(map, 'target');
    if (!_validRuleTargets.contains(target)) {
      throw FormatException('未知 target: $target');
    }
    final value = map['value'];
    if (value == null) {
      throw const FormatException('缺 value');
    }
    // value 列为 text:String 原样,其余类型 toString(与 AppendRuleRepository.add 同口径)
    return _LegacyRule(
      index: _readInt(map, 'index'),
      ruleType: _readString(map, 'name'),
      target: target,
      value: value is String ? value : value.toString(),
    );
  }

  /// 读旧选中 id;键不存在视为无选中返回 null。
  int? _readSelectedId() {
    if (!_profileStorage.allKeys.contains(_selectedProfileIdKey)) return null;
    return _profileStorage.getInt(_selectedProfileIdKey);
  }

  /// upsert app_state 单行(id 恒为 1)。app_state 无主键约束,不能依赖
  /// insertOnConflictUpdate(无冲突目标可用),以 id=1 读判实现。
  Future<void> _upsertAppState(AppDatabase db, int profileId) async {
    final existing =
        await (db.select(db.appState)..where((t) => t.id.equals(1))).getSingleOrNull();
    if (existing == null) {
      await db.into(db.appState).insert(
            AppStateCompanion.insert(
              id: const Value(1),
              selectedProfileId: Value(profileId),
            ),
          );
    } else {
      await (db.update(db.appState)..where((t) => t.id.equals(1)))
          .write(AppStateCompanion(selectedProfileId: Value(profileId)));
    }
  }

  // ---------------- JSON 读取辅助(类型不符即抛,交由逐条 try/catch 跳过) ----------------

  Map<String, dynamic> _decodeObject(String? json) {
    if (json == null || json.isEmpty) {
      throw const FormatException('空条目');
    }
    final decoded = jsonDecode(json);
    if (decoded is! Map) {
      throw const FormatException('非 JSON 对象');
    }
    return Map<String, dynamic>.from(decoded);
  }

  Map<String, dynamic> _readObject(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value is! Map) {
      throw FormatException('字段 $key 缺失或非对象');
    }
    return Map<String, dynamic>.from(value);
  }

  int _readInt(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value is! num) {
      throw FormatException('字段 $key 缺失或非数字: $value');
    }
    return value.toInt();
  }

  int? _readIntOrNull(Object? map, String key) {
    if (map is! Map) return null;
    final value = map[key];
    if (value == null) return null;
    if (value is! num) {
      throw FormatException('字段 $key 非数字: $value');
    }
    return value.toInt();
  }

  String _readString(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value is! String) {
      throw FormatException('字段 $key 缺失或非字符串: $value');
    }
    return value;
  }

  /// 读可空字符串字段;缺键/JSON null/**空串**统一归一为 null(与 cubits
  /// 写入路径的「空串→null」口径一致)。非字符串值照抛(交由逐条 try/catch 跳过)。
  String? _readStringOrNull(Map<String, dynamic> map, String key) {
    final value = map[key];
    if (value == null) return null;
    if (value is! String) {
      throw FormatException('字段 $key 非字符串: $value');
    }
    return value.isEmpty ? null : value;
  }
}

/// 旧规则私有 DTO(仅承载迁移所需字段;`name` 映射为 DB 的 ruleType)。
class _LegacyRule {
  final int index;
  final String ruleType;
  final String target;
  final String value;

  const _LegacyRule({
    required this.index,
    required this.ruleType,
    required this.target,
    required this.value,
  });
}
