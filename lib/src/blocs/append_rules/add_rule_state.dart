part of 'add_rule_cubit.dart';

/// 添加规则表单状态。
final class AddRuleState extends Equatable {
  final AppendRuleTarget target;
  final RuleConfig inputConfig;
  final String? ruleValue;

  const AddRuleState({
    required this.target,
    required this.inputConfig,
    this.ruleValue,
  });

  @override
  List<Object?> get props => [target, inputConfig, ruleValue];

  AddRuleState copyWith({
    AppendRuleTarget? target,
    RuleConfig? inputConfig,
    String? ruleValue,
  }) {
    return AddRuleState(
      target: target ?? this.target,
      inputConfig: inputConfig ?? this.inputConfig,
      ruleValue: ruleValue ?? this.ruleValue,
    );
  }
}
