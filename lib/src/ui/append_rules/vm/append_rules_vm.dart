import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/data/append_rule_storage.dart';
import 'package:clash_sing_app/src/data/models/append_rule.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'append_rules_vm.g.dart';

class AppendRulesState {
  final List<int> indices;
  final List<int> selectedIndices;

  const AppendRulesState({required this.indices, required this.selectedIndices});

  AppendRulesState copyWith({List<int>? indices, List<int>? selectedIndices}) {
    return AppendRulesState(
      indices: indices ?? this.indices,
      selectedIndices: selectedIndices ?? this.selectedIndices,
    );
  }
}

@riverpod
class AppendRulesVm extends _$AppendRulesVm {
  @override
  AppendRulesState build() {
    return AppendRulesState(indices: AppendRuleStorage().allIndices(), selectedIndices: []);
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
    if (ref.read(proxyStateStreamProvider).value == ProxyState.started) {
      final profile = ProfileManager().getSelectedProfile();
      if (profile != null) {
        ref.read(stateWrapperVMProvider.notifier).onSelectSubscription(profile.id);
      }
    } else {
      await MergeSingboxConfig.merge();
    }
  }
}
