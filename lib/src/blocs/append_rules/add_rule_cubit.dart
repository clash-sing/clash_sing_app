import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/data/models/append_rule.dart';
import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'add_rule_state.dart';

/// 添加规则中枢：只持有表单数据态；`GlobalKey<FormState>` 由对话框持有。
class AddRuleCubit extends Cubit<AddRuleState> {
  AddRuleCubit()
    : super(
        AddRuleState(
          target: AppendRuleTarget.direct,
          inputConfig: RuleRegistry.rules[RuleRegistry.domain]!,
        ),
      );

  void updateTarget(AppendRuleTarget target) {
    emit(state.copyWith(target: target));
  }

  void updateRuleConfig(RuleConfig inputConfig) {
    emit(state.copyWith(inputConfig: inputConfig));
  }

  void updateRuleValue(String ruleValue) {
    emit(state.copyWith(ruleValue: ruleValue));
  }

  /// 保存规则；调用方需先完成表单校验与 save（写入 ruleValue）。
  AppendRule? submit() {
    final raw = state.ruleValue?.trim();
    if (raw == null || raw.isEmpty) return null;
    dynamic value = raw;
    if (state.inputConfig.type == RuleInputType.number) {
      value = int.parse(raw);
    } else if (state.inputConfig.type == RuleInputType.boolean) {
      value = raw == 'true';
    }
    return AppendRuleStorage().save(
      target: state.target,
      config: state.inputConfig,
      value: value,
    );
  }
}
