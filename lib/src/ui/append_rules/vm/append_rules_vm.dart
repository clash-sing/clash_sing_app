import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:clash_sing_app/src/data/models/append_rule.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item_vm.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'append_rules_vm.g.dart';

class AppendRulesState {
  final List<int> indices;
  final List<int> selectedIndices;
  final List<RouteRule> rules;

  const AppendRulesState({
    required this.indices,
    required this.selectedIndices,
    required this.rules,
  });

  AppendRulesState copyWith({
    List<int>? indices,
    List<int>? selectedIndices,
    List<RouteRule>? rules,
  }) {
    return AppendRulesState(
      indices: indices ?? this.indices,
      selectedIndices: selectedIndices ?? this.selectedIndices,
      rules: rules ?? this.rules,
    );
  }
}

@riverpod
class AppendRulesVm extends _$AppendRulesVm {
  @override
  AppendRulesState build() {
    final List<RouteRule> rules = [];
    final profileId = ref.watch(stateWrapperVMProvider.select((s) => s.profileId));
    if (profileId > 0) {
      final subscriptionItemState = ref.watch(subscriptionItemVMProvider(profileId)).value;
      if (subscriptionItemState == null) {
        rules.clear();
      } else {
        rules.addAll(
          subscriptionItemState.singBox.route.rules.where((rule) => rule.outbound != null),
        );
      }
    } else {
      rules.clear();
    }
    return AppendRulesState(
      indices: AppendRuleStorage().allIndices(),
      selectedIndices: [],
      rules: rules,
    );
  }

  void toggle(AppendRule rule) {
    final newSelectedIndices = [...state.selectedIndices];
    if (newSelectedIndices.contains(rule.index)) {
      newSelectedIndices.remove(rule.index);
    } else {
      newSelectedIndices.add(rule.index);
    }
    state = state.copyWith(selectedIndices: newSelectedIndices);
  }

  void deleteSelected() {
    if (state.selectedIndices.isEmpty) {
      return;
    }
    AppendRuleStorage().delete(state.selectedIndices);
    state = state.copyWith(indices: AppendRuleStorage().allIndices(), selectedIndices: []);
  }

  void afterAdd(AppendRule rule) {
    final newSelectedIndices = [...state.indices];
    newSelectedIndices.insert(0, rule.index);
    state = state.copyWith(indices: newSelectedIndices);
  }

  void selectAll() {
    state = state.copyWith(selectedIndices: state.indices);
  }

  void deselectAll() {
    state = state.copyWith(selectedIndices: []);
  }

  Future<void> applyAppendRules() async {
    final profileId = ref.read(stateWrapperVMProvider).profileId;
    if (profileId > 0) {
      ref.read(stateWrapperVMProvider.notifier).onSelectSubscription(profileId);
    }
  }
}
