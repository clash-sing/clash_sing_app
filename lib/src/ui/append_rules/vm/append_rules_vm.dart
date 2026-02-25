import 'package:clash_sing_app/src/data/append_rule_storage.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'append_rules_vm.g.dart';
class AppendRulesState {
  final List<int> indices;

  const AppendRulesState({required this.indices});

  AppendRulesState copyWith({List<int>? indices}) {
    return AppendRulesState(indices: indices ?? this.indices);
  }
}

@riverpod
class AppendRulesVm extends _$AppendRulesVm {
  @override
  AppendRulesState build() {
    return AppendRulesState(indices: AppendRuleStorage().allIndices());
  }
}

