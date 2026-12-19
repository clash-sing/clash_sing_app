part of 'add_rule_cubit.dart';

/// 添加规则表单状态。
final class AddRuleState extends Equatable {
  final AppendRuleTarget target;

  /// 去向是代理时指定的代理组；null 是默认代理组。
  final String? group;
  final RuleConfig inputConfig;
  final String? ruleValue;

  const AddRuleState({
    required this.target,
    this.group,
    required this.inputConfig,
    this.ruleValue,
  });

  @override
  List<Object?> get props => [target, group, inputConfig, ruleValue];

  AddRuleState copyWith({
    AppendRuleTarget? target,
    ValueGetter<String?>? group,
    RuleConfig? inputConfig,
    String? ruleValue,
  }) {
    return AddRuleState(
      target: target ?? this.target,
      group: group != null ? group() : this.group,
      inputConfig: inputConfig ?? this.inputConfig,
      ruleValue: ruleValue ?? this.ruleValue,
    );
  }
}
