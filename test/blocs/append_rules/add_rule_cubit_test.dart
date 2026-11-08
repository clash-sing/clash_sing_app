import 'dart:io';

import 'package:clash_sing_app/src/blocs/append_rules/add_rule_cubit.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_path_provider.dart';

void main() {
  late AppDatabase db;
  late Directory tmpDir;
  late ProfileRepository profileRepo;
  late AppendRuleRepository repo;

  setUp(() async {
    // memory 库 + await ready 后经构造注入 Cubit，
    // 与生产「启动链 await ready 后同步读即最新」同语义
    tmpDir = await Directory.systemTemp.createTemp('add_rule_cubit_test');
    db = AppDatabase(NativeDatabase.memory());
    profileRepo = ProfileRepository(
      db: db,
      pathOf: testProfilePathOf(tmpDir.path),
    );
    await profileRepo.ready;
    repo = AppendRuleRepository(db: db);
    await repo.ready;
  });

  tearDown(() async {
    await db.close();
    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {}
  });

  test('初始状态为直连目标 + 默认规则类型', () {
    final cubit = AddRuleCubit(repository: repo);
    addTearDown(cubit.close);

    expect(cubit.state.target, AppendRuleTarget.direct);
    expect(cubit.state.inputConfig, RuleRegistry.rules[RuleRegistry.domain]);
  });

  test('缺省构造经 sl 服务定位器取仓库（生产装配路径，回归）', () async {
    // 断链清零后 AddRuleCubit 回退经 sl 取依赖：注册后缺省构造须可用
    sl.registerSingleton<AppendRuleRepository>(repo);
    addTearDown(sl.reset);

    final cubit = AddRuleCubit();
    addTearDown(cubit.close);
    cubit.updateRuleValue('sl.example.com');

    final entry = await cubit.submit();

    expect(entry, isNotNull);
    expect(entry!.value, 'sl.example.com');
    expect(repo.globalRules(), hasLength(1));
  });

  test('updateTarget / updateRuleConfig / updateRuleValue 更新状态', () {
    final cubit = AddRuleCubit(repository: repo);
    addTearDown(cubit.close);

    cubit.updateTarget(AppendRuleTarget.reject);
    cubit.updateRuleValue('example.com');

    expect(cubit.state.target, AppendRuleTarget.reject);
    expect(cubit.state.ruleValue, 'example.com');
  });

  test('submit 默认落全局层：target/ruleType 取表单值，仓库同步读可见', () async {
    final cubit = AddRuleCubit(repository: repo);
    addTearDown(cubit.close);
    cubit.updateTarget(AppendRuleTarget.reject);
    cubit.updateRuleValue('example.com');

    final entry = await cubit.submit();

    expect(entry, isNotNull);
    expect(entry!.profileId, isNull);
    // target 为库表合法小写值；ruleType 为表单选中的规则类型名
    expect(entry.target, 'reject');
    expect(entry.ruleType, RuleRegistry.domain);
    expect(entry.value, 'example.com');
    expect(repo.globalRules(), hasLength(1));
  });

  test('submit 将 number 类型值转换为 int（value 列存字符串形式）', () async {
    final cubit = AddRuleCubit(repository: repo);
    addTearDown(cubit.close);
    final numberConfig = RuleRegistry.rules.values.firstWhere(
      (config) => config.type == RuleInputType.number,
    );
    cubit.updateRuleConfig(numberConfig);
    cubit.updateRuleValue('123');

    final entry = await cubit.submit();

    expect(entry, isNotNull);
    expect(entry!.value, '123');
  });

  test('submit 空值时返回 null', () async {
    final cubit = AddRuleCubit(repository: repo);
    addTearDown(cubit.close);

    expect(await cubit.submit(), isNull);
  });

  test('submit 带 profileId 落该订阅层，不进全局层', () async {
    // append_rules.profile_id 有外键：先建真实 profile 行取 id
    final profileId = await profileRepo.addProfile(
      entry: ProfileEntry(
        id: 0,
        userOrder: 0,
        name: 'A',
        url: 'https://example.com/sub',
      ),
      configJson: '{}',
    );
    final cubit = AddRuleCubit(profileId: profileId, repository: repo);
    addTearDown(cubit.close);
    cubit.updateRuleValue('per.example.com');

    final entry = await cubit.submit();

    expect(entry, isNotNull);
    expect(entry!.profileId, profileId);
    expect(repo.rulesOf(profileId), hasLength(1));
    expect(repo.globalRules(), isEmpty);
  });
}
