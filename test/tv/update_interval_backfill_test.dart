import 'dart:io';

import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/tv/update_interval_backfill.dart';
import 'package:clash_sing_app/src/ui/subs/tv/web_import_page_tv.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late AppDatabase db;
  late Directory tmpDir;
  late ProfileRepository repo;

  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    tmpDir = await Directory.systemTemp.createTemp('update_interval_backfill_test');
    repo = ProfileRepository(db: db, pathOf: (id) async => p.join(tmpDir.path, 'profile_$id.json'));
  });

  tearDown(() async {
    await db.close();
    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {}
  });

  final lastUpdated = DateTime(2026, 1, 2, 3, 4);

  Future<int> add(String name, int? interval) => repo.addProfile(
        entry: ProfileEntry(
          id: 0,
          userOrder: 0,
          name: name,
          url: 'https://example.com/$name',
          autoUpdateInterval: interval,
          lastUpdated: lastUpdated,
        ),
        configJson: '{"cfg":"$name"}',
      );

  test('电视上周期为空的订阅补成和新导入一样的周期，其余字段和配置文件不动', () async {
    final emptyId = await add('old', null);
    final setId = await add('set', 60);

    await fillMissingUpdateInterval(repo, isTv: true);

    final old = repo.getProfile(emptyId)!;
    expect(old.autoUpdateInterval, WebImportPageTv.defaultAutoUpdateMinutes);
    expect(old.name, 'old');
    expect(old.url, 'https://example.com/old');
    expect(old.lastUpdated, lastUpdated);
    expect(repo.getProfile(setId)!.autoUpdateInterval, 60);
    expect(await File(p.join(tmpDir.path, 'profile_$emptyId.json')).readAsString(), '{"cfg":"old"}');
  });

  test('不是电视时不补：手机和桌面上周期为空是用户选的「不自动更新」', () async {
    final id = await add('phone', null);

    await fillMissingUpdateInterval(repo, isTv: false);

    expect(repo.getProfile(id)!.autoUpdateInterval, isNull);
  });
}
