import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:clash_sing_app/src/data/models/append_rule.dart';
import 'package:material_ui/material_ui.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'add_rule_vm.g.dart';

class AddRuleState {
  final AppendRuleTarget target;
  final RuleConfig inputConfig;
  final String? ruleValue;
  const AddRuleState({
    required this.target,
    required this.inputConfig,
    this.ruleValue,
  });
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

@riverpod
class AddRuleVm extends _$AddRuleVm {
  final GlobalKey<FormState> formKey = GlobalKey<FormState>();

  @override
  AddRuleState build() {
    return AddRuleState(
      target: AppendRuleTarget.direct,
      inputConfig: RuleRegistry.rules[RuleRegistry.domain]!,
    );
  }

  void updateTarget(AppendRuleTarget target) {
    state = state.copyWith(target: target);
  }
  void updateRuleConfig(RuleConfig inputConfig) {
    state = state.copyWith(inputConfig: inputConfig);
  }
  void updateRuleValue(String ruleValue) {
    state = state.copyWith(ruleValue: ruleValue);
  }

  String? validateRuleValue(String? value) {
    if (value == null || value.trim().isEmpty) {
      return S.of(formKey.currentContext!).pleaseInputRule;
    }
    if (state.inputConfig.regex !=  null) {
      if (!RegExp(state.inputConfig.regex!).hasMatch(value)) {
        return S.of(formKey.currentContext!).ruleFormatError;
      }
    }
    return null;
  }

  AppendRule? submit() {
    if (formKey.currentState?.validate() == true) {
      formKey.currentState?.save();
      dynamic value = state.ruleValue!.trim();
      if (state.inputConfig.type == RuleInputType.number) {
        value = int.parse(state.ruleValue!.trim());
      } else if (state.inputConfig.type == RuleInputType.boolean) {
        value = state.ruleValue!.trim() == 'true';
      }
      return AppendRuleStorage().save(
        target: state.target,
        config: state.inputConfig,
        value: value,
      );
    }
    return null;
  }
}