import 'dart:io';
import 'dart:math' show max;

import 'package:drift/drift.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

import '../../utils/app_logger.dart';
import 'db.dart';

/// 订阅档案仓库:profiles 行 CRUD + 选中态(app_state 单行)维护 + 配置文件落盘。
///
/// 读方法([getProfiles] / [getProfile] / [selectedProfileId])为同步——基于内存
/// 缓存:构造时异步加载一次([ready] 可确定性 await 其完成),且每个变更方法
/// 完成后必定刷新(含失败路径),因此「await 过 [ready] 或任一变更方法后」
/// 同步读即为最新数据。
///
/// 写方法直接落 [AppDatabase](测试注入 `NativeDatabase.memory()`);配置文件按
/// [pathOf] 派生路径原子写(`.tmp` 写入后 rename 替换),父目录由默认实现
/// `CoreStorage().getProfilePath` 保证存在。
class ProfileRepository {
  ProfileRepository({AppDatabase? db, Future<String> Function(int id)? pathOf})
      : _db = db ?? AppDatabase.instance,
        _pathOf = pathOf ?? CoreStorage().getProfilePath {
    // 构造即触发首次缓存加载(不阻塞构造);变更方法会先等它完成再动库
    _initialLoad = _reload();
  }

  final AppDatabase _db;
  final Future<String> Function(int id) _pathOf;

  /// 构造触发的首次缓存加载;所有变更方法先 await 它,避免与初始加载交错。
  late final Future<void> _initialLoad;

  /// 初始化入口:构造触发的首次缓存加载的 future。
  /// 启动链 await 它即可确定性保证后续同步读已就绪(不经变更也能拿到最新缓存)。
  Future<void> get ready => _initialLoad;

  /// 重新读数据库:另一个进程(安卓的后台更新)写过以后,这里的缓存还是旧的。
  Future<void> refresh() => _initialLoad.then((_) => _reload());

  /// 内存缓存:profiles 按 userOrder 升序;选中态镜像 app_state 行的选中列。
  List<ProfileEntry> _profilesCache = const [];
  int? _selectedCache;

  // ---------------- 同步读(内存缓存) ----------------

  /// 全部订阅,按 userOrder 升序。
  List<ProfileEntry> getProfiles() => _profilesCache;

  /// 按 id 取订阅行,不存在返回 null。
  ProfileEntry? getProfile(int id) {
    for (final entry in _profilesCache) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  /// 当前选中订阅 id;app_state 无行或选中列为空均返回 null。
  int? get selectedProfileId => _selectedCache;

  // ---------------- 变更(先落库,后刷新缓存) ----------------

  /// 新增订阅:返回自增 id。
  ///
  /// - `entry.id` / `entry.userOrder` 忽略入参——id 由 DB 自增,
  ///   userOrder = 现有最大 + 1(空表为 0);其余列逐列落库;
  /// - 表中首个订阅自动写为选中态;
  /// - 行落库后按 `_pathOf(id)` 原子写配置文件。
  Future<int> addProfile({
    required ProfileEntry entry,
    required String configJson,
  }) async {
    await _initialLoad;
    final id = await _db.transaction(() async {
      final existing = await _db.select(_db.profiles).get();
      final nextOrder =
          existing.isEmpty ? 0 : existing.map((e) => e.userOrder).reduce(max) + 1;
      final newId = await _db.into(_db.profiles).insert(
            // toCompanion(true):null 个性化列置 absent,由列默认值承接
            entry.toCompanion(true).copyWith(
                  id: const Value.absent(),
                  userOrder: Value(nextOrder),
                ),
          );
      // 首个订阅自动成为选中态
      if (existing.isEmpty) {
        await _writeSelected(newId);
      }
      return newId;
    });
    // 行已提交;文件写失败异常继续上抛,但 finally 保证缓存刷新——
    // 该行必须经同步读可见,否则 updateProfile(configJson:) 修复通道不可达
    try {
      await _atomicWrite(await _pathOf(id), configJson);
    } finally {
      await _reload();
    }
    return id;
  }

  /// 整行更新订阅:null 列写回 NULL(= 清除该按订阅个性化,回退全局);
  /// [configJson] 非空时原子重写配置文件。换好文件才提交行:中途失败或进程被结束时,
  /// 不会留下「更新时间是新的、内容是旧的」。
  Future<void> updateProfile(ProfileEntry entry, {String? configJson}) async {
    await _initialLoad;
    // 行更新与文件写任一失败,行都回滚并上抛;finally 保证缓存与数据库一致
    try {
      await _db.transaction(() async {
        // toCompanion(false):null 列保留为 Value(null) → 整行替换语义
        await (_db.update(_db.profiles)..where((t) => t.id.equals(entry.id)))
            .write(entry.toCompanion(false).copyWith(id: const Value.absent()));
        if (configJson != null) {
          await _atomicWrite(await _pathOf(entry.id), configJson);
        }
      });
    } finally {
      await _reload();
    }
  }

  /// 删除订阅。单事务:删行(外键 CASCADE 清该订阅的 append_rules、
  /// SET NULL 置空选中态)→ 若删的正是选中项,顺延剩余订阅中 userOrder 最小者
  /// 为选中(无剩余则保持空)。事务成功后 best-effort 删配置文件
  /// (不存在或删除失败均不抛,仅记日志)。
  Future<void> deleteProfile(int id) async {
    await _initialLoad;
    await _db.transaction(() async {
      final state = await _db.select(_db.appState).getSingleOrNull();
      final wasSelected = state?.selectedProfileId == id;
      await (_db.delete(_db.profiles)..where((t) => t.id.equals(id))).go();
      if (wasSelected) {
        final rest = await (_db.select(_db.profiles)
              ..orderBy([(t) => OrderingTerm.asc(t.userOrder)]))
            .get();
        await _writeSelected(rest.firstOrNull?.id);
      }
    });
    // best-effort:文件不存在/删除失败不阻断,仅记日志
    try {
      final file = File(await _pathOf(id));
      if (await file.exists()) {
        await file.delete();
      }
    } catch (error) {
      AppLogger.w('删除订阅配置文件失败(忽略)', tag: 'ProfileRepository', error: error);
    }
    await _reload();
  }

  /// 按传入顺序重写 userOrder = 列表索引(0..n-1)。
  Future<void> reorderProfiles(List<ProfileEntry> ordered) async {
    await _initialLoad;
    await _db.batch((batch) {
      for (var i = 0; i < ordered.length; i++) {
        batch.update(
          _db.profiles,
          ProfilesCompanion(userOrder: Value(i)),
          where: (t) => t.id.equals(ordered[i].id),
        );
      }
    });
    await _reload();
  }

  /// 切换选中订阅:upsert app_state 单行(id 恒为 1)。
  Future<void> selectProfile(int id) async {
    await _initialLoad;
    await _writeSelected(id);
    await _reload();
  }

  // ---------------- 内部工具 ----------------

  /// upsert app_state 单行(id 恒为 1):行不存在则插入,存在则覆盖选中列
  /// (含显式置空——present 的 Value(null) 在 SET 子句中写 NULL)。
  /// app_state 无主键约束,不能依赖 insertOnConflictUpdate(无冲突目标可用),
  /// 以 id=1 读判实现 upsert。
  Future<void> _writeSelected(int? profileId) async {
    final existing =
        await (_db.select(_db.appState)..where((t) => t.id.equals(1)))
            .getSingleOrNull();
    if (existing == null) {
      await _db.into(_db.appState).insert(
            AppStateCompanion.insert(
              id: const Value(1),
              selectedProfileId: Value(profileId),
            ),
          );
    } else {
      await (_db.update(_db.appState)..where((t) => t.id.equals(1)))
          .write(AppStateCompanion(selectedProfileId: Value(profileId)));
    }
  }

  /// 原子写配置文件:先写 `<path>.tmp` 并 flush 落盘,再 rename 替换目标文件,
  /// 避免读侧见到半截 JSON。目标父目录由 getProfilePath(或注入的 pathOf)保证。
  Future<void> _atomicWrite(String path, String content) async {
    final tmp = File('$path.tmp');
    await tmp.writeAsString(content, flush: true);
    await tmp.rename(path);
  }

  /// 从 DB 重拉内存缓存(profiles 按 userOrder 升序 + app_state 选中列)。
  Future<void> _reload() async {
    final rows = await (_db.select(_db.profiles)
          ..orderBy([(t) => OrderingTerm.asc(t.userOrder)]))
        .get();
    final state = await _db.select(_db.appState).getSingleOrNull();
    _profilesCache = rows;
    _selectedCache = state?.selectedProfileId;
  }
}
