import 'package:clash_sing_app/src/blocs/append_rules/add_rule_cubit.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(AppendRuleStorage.mockInit);

  test('初始状态为直连目标 + 默认规则类型', () {
    final cubit = AddRuleCubit();
    addTearDown(cubit.close);

    expect(cubit.state.target, AppendRuleTarget.direct);
    expect(cubit.state.inputConfig, RuleRegistry.rules[RuleRegistry.domain]);
  });

  test('updateTarget / updateRuleConfig / updateRuleValue 更新状态', () {
    final cubit = AddRuleCubit();
    addTearDown(cubit.close);

    cubit.updateTarget(AppendRuleTarget.reject);
    cubit.updateRuleValue('example.com');

    expect(cubit.state.target, AppendRuleTarget.reject);
    expect(cubit.state.ruleValue, 'example.com');
  });

  test('submit 将 number 类型值转换为 int', () {
    final cubit = AddRuleCubit();
    addTearDown(cubit.close);
    final numberConfig = RuleRegistry.rules.values.firstWhere(
      (config) => config.type == RuleInputType.number,
    );
    cubit.updateRuleConfig(numberConfig);
    cubit.updateRuleValue('123');

    final rule = cubit.submit();

    expect(rule, isNotNull);
  });

  test('submit 空值时返回 null', () {
    final cubit = AddRuleCubit();
    addTearDown(cubit.close);

    expect(cubit.submit(), isNull);
  });
}
