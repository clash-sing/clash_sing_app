import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

class _TestRepo {
  _TestRepo(this.dir);

  final Directory dir;

  void writeFiles({
    required String version,
    int migrationBuild = 83,
    bool enableOverride = false,
  }) {
    final overrideBlock = enableOverride
        ? '''
dependency_overrides:
  flutter_sing_box:
    path: ../flutter_sing_box
'''
        : '''
# dependency_overrides:
#   flutter_sing_box:
#     path: ../flutter_sing_box
''';

    File('${dir.path}/pubspec.yaml').writeAsStringSync('''
name: clash_sing_app
version: $version
$overrideBlock''');

    final migrationFile =
        File('${dir.path}/lib/src/storage/db/migration_runner.dart');
    migrationFile.parent.createSync(recursive: true);
    migrationFile.writeAsStringSync(
      'const int kV1MigrationBuild = $migrationBuild;\n',
    );
  }

  void git(List<String> args) {
    final result = Process.runSync(
      'git',
      args,
      workingDirectory: dir.path,
    );
    expect(
      result.exitCode,
      0,
      reason: 'git ${args.join(' ')} failed: ${result.stderr}',
    );
  }

  void commitAll(String message) {
    git(['add', '.']);
    git(['commit', '-m', message]);
  }

  void tag(String name) {
    git(['tag', name]);
  }

  ProcessResult runCheck(
    List<String> args, {
    Map<String, String>? environment,
  }) {
    final env = <String, String>{
      ...Platform.environment,
      'GITHUB_ACTIONS': 'false',
      ...?environment,
    };
    return Process.runSync(
      'bash',
      ['scripts/check_release_ready.sh', ...args],
      workingDirectory: dir.path,
      environment: env,
    );
  }
}

_TestRepo _createRepo({
  String initialVersion = '2.4.0+86',
  int initialMigrationBuild = 83,
  String? initialTag = 'v2.4.0',
}) {
  final dir = Directory.systemTemp.createTempSync('check_release_ready_test_');
  addTearDown(() {
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  });

  final scriptDest = File('${dir.path}/scripts/check_release_ready.sh');
  scriptDest.parent.createSync(recursive: true);
  File('scripts/check_release_ready.sh').copySync(scriptDest.path);

  final repo = _TestRepo(dir);
  repo.git(['init', '-b', 'main']);
  repo.git(['config', 'user.name', 'Test']);
  repo.git(['config', 'user.email', 'test@example.com']);
  repo.git(['config', 'commit.gpgsign', 'false']);
  repo.writeFiles(
    version: initialVersion,
    migrationBuild: initialMigrationBuild,
  );
  repo.commitAll('initial');
  if (initialTag != null) {
    repo.tag(initialTag);
  }
  return repo;
}

void main() {
  group('默认本地模式', () {
    test('版本号与构建号均递增时通过', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.5.0+87');
      repo.commitAll('bump 2.5.0+87');

      final res = repo.runCheck([]);
      expect(res.exitCode, 0, reason: '${res.stdout}\n${res.stderr}');
    });

    test('构建号未递增时失败', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.5.0+86');
      repo.commitAll('bump version only');

      final res = repo.runCheck([]);
      expect(res.exitCode, isNonZero);
      expect('${res.stdout}${res.stderr}', contains('构建号未递增'));
    });

    test('构建号递增但对应版本 tag 已存在时失败', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.4.0+87');
      repo.commitAll('bump build only');

      final res = repo.runCheck([]);
      expect(res.exitCode, isNonZero);
      expect('${res.stdout}${res.stderr}', contains('v2.4.0'));
    });

    test('main 上存在未合回 develop 的新 tag 时按 main 上最新 tag 校验', () {
      final repo = _createRepo();
      repo.git(['checkout', '-b', 'develop']);
      repo.writeFiles(version: '2.6.0+87');
      repo.commitAll('develop bump 2.6.0+87');

      repo.git(['checkout', 'main']);
      repo.writeFiles(version: '2.5.0+87');
      repo.commitAll('main release 2.5.0+87');
      repo.tag('v2.5.0');

      repo.git(['checkout', 'develop']);
      final res = repo.runCheck([]);
      expect(res.exitCode, isNonZero);
      expect('${res.stdout}${res.stderr}', contains('v2.5.0'));
    });
  });

  group('--tag 模式', () {
    test('HEAD 已打目标 tag 时排除自身并以上一版本 tag 为基线通过', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.5.0+87');
      repo.commitAll('release 2.5.0+87');
      repo.tag('v2.5.0');

      final res = repo.runCheck(['--tag', 'v2.5.0']);
      expect(res.exitCode, 0, reason: '${res.stdout}\n${res.stderr}');
    });

    test('main 已前进到更高版本 tag 时重跑旧 tag 仍对比其实际前驱', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.5.0+87');
      repo.commitAll('release 2.5.0+87');
      repo.tag('v2.5.0');
      repo.writeFiles(version: '2.6.0+88');
      repo.commitAll('release 2.6.0+88');
      repo.tag('v2.6.0');

      repo.git(['checkout', 'v2.5.0']);
      final res = repo.runCheck(['--tag', 'v2.5.0']);
      expect(res.exitCode, 0, reason: '${res.stdout}\n${res.stderr}');
    });

    test('目标 tag 构建号未递增时失败', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.5.0+86');
      repo.commitAll('bad release 2.5.0+86');
      repo.tag('v2.5.0');

      final res = repo.runCheck(['--tag', 'v2.5.0']);
      expect(res.exitCode, isNonZero);
      expect('${res.stdout}${res.stderr}', contains('构建号未递增'));
    });

    test('目标 tag 与 pubspec 版本号不一致时失败', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.5.0+87');
      repo.commitAll('release 2.5.0+87');
      repo.tag('v2.5.1');

      final res = repo.runCheck(['--tag', 'v2.5.1']);
      expect(res.exitCode, isNonZero);
      expect('${res.stdout}${res.stderr}', contains('不一致'));
    });

    test('kV1MigrationBuild 被修改时失败', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.5.0+87', migrationBuild: 84);
      repo.commitAll('modify migration build');
      repo.tag('v2.5.0');

      final res = repo.runCheck(['--tag', 'v2.5.0']);
      expect(res.exitCode, isNonZero);
      expect('${res.stdout}${res.stderr}', contains('迁移门槛常量已被修改'));
    });
  });

  group('--pr 模式', () {
    test('版本未变更时提向 develop 正常通过且无 notice', () {
      final repo = _createRepo();
      final res = repo.runCheck(
        ['--pr', '--base', 'develop'],
        environment: {'GITHUB_ACTIONS': 'true'},
      );
      expect(res.exitCode, 0, reason: '${res.stdout}\n${res.stderr}');
      expect('${res.stdout}', isNot(contains('::notice::')));
    });

    test('版本未变更时提向 main 通过并输出 notice 提醒', () {
      final repo = _createRepo();
      final res = repo.runCheck(
        ['--pr', '--base', 'main'],
        environment: {'GITHUB_ACTIONS': 'true'},
      );
      expect(res.exitCode, 0, reason: '${res.stdout}\n${res.stderr}');
      expect('${res.stdout}', contains('::notice::'));
    });

    test('版本号与构建号同时递增时提向 main 通过', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.5.0+87');
      repo.commitAll('bump 2.5.0+87');

      final res = repo.runCheck(['--pr', '--base', 'main']);
      expect(res.exitCode, 0, reason: '${res.stdout}\n${res.stderr}');
    });

    test('主版本号已变但构建号未递增时失败（main 与 develop）', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.5.0+86');
      repo.commitAll('bump version only');

      for (final base in ['main', 'develop']) {
        final res = repo.runCheck(['--pr', '--base', base]);
        expect(res.exitCode, isNonZero, reason: 'base=$base 应失败');
        expect('${res.stdout}${res.stderr}', contains('构建号未递增'));
      }
    });

    test('构建号已递增但主版本号未变且 tag 已存在时失败', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.4.0+87');
      repo.commitAll('bump build only');

      final res = repo.runCheck(['--pr', '--base', 'main']);
      expect(res.exitCode, isNonZero);
      expect('${res.stdout}${res.stderr}', contains('v2.4.0'));
    });

    test('启用 dependency_overrides 时失败', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.4.0+86', enableOverride: true);
      repo.commitAll('enable override');

      final res = repo.runCheck(['--pr', '--base', 'develop']);
      expect(res.exitCode, isNonZero);
      expect('${res.stdout}${res.stderr}', contains('dependency_overrides'));
    });

    test('kV1MigrationBuild 被修改时失败', () {
      final repo = _createRepo();
      repo.writeFiles(version: '2.4.0+86', migrationBuild: 84);
      repo.commitAll('modify migration build');

      final res = repo.runCheck(['--pr', '--base', 'develop']);
      expect(res.exitCode, isNonZero);
      expect('${res.stdout}${res.stderr}', contains('迁移门槛常量已被修改'));
    });
  });

  group('工作流接入配置', () {
    test('release.yml verify-tag 拉取 tags 并调用 --tag 模式', () {
      final content =
          File('.github/workflows/release.yml').readAsStringSync();
      expect(content, contains('fetch-tags: true'));
      expect(content, contains('./scripts/check_release_ready.sh --tag "\$TAG"'));
    });

    test('ci.yml 拉取 tags、经 env 传递 BASE_REF 并调用 --pr 模式', () {
      final content = File('.github/workflows/ci.yml').readAsStringSync();
      expect(content, contains('fetch-tags: true'));
      expect(content, contains('BASE_REF: \${{ github.base_ref }}'));
      expect(
        content,
        contains('./scripts/check_release_ready.sh --pr --base "\$BASE_REF"'),
      );
    });
  });
}
