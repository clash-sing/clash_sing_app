import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'tables.dart';

part 'app_database.g.dart';

/// App 全局数据库:订阅(profiles)/追加规则(append_rules)/选中态(app_state)。
///
/// 正式环境经 [instance] 获取单例(平台数据库文件 + 后台 isolate 连接);
/// 测试可显式传入其他连接,如 `AppDatabase(NativeDatabase.memory())`。
@DriftDatabase(tables: [Profiles, AppendRules, AppState])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  static AppDatabase? _instance;

  /// 全局单例:首次访问时以默认平台连接创建。
  static AppDatabase get instance =>
      _instance ??= AppDatabase(_openConnection());

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        beforeOpen: (details) async {
          // SQLite 默认不启用外键约束,每次打开连接都须显式开启,
          // 以保证删订阅时 CASCADE 清规则 / SET NULL 置空选中态生效
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// 默认平台连接:sqlite3 运行在后台 isolate,避免大事务阻塞 UI。
  ///
  /// 数据库文件 `clash_sing.db`:
  /// - Windows:应用支持目录(持久数据,系统不清理;不用缓存目录)
  /// - 其他平台(Android 兜底):文档目录,与 profiles/ 配置目录同级
  static QueryExecutor _openConnection({String fileName = 'clash_sing.db'}) {
    return LazyDatabase(() async {
      final dir = Platform.isWindows
          ? await getApplicationSupportDirectory()
          : await getApplicationDocumentsDirectory();
      return NativeDatabase.createInBackground(File(p.join(dir.path, fileName)));
    });
  }
}
