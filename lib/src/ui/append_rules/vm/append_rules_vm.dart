import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/common/bloc_bridge_providers.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:clash_sing_app/src/data/models/append_rule.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'append_rules_vm.g.dart';

class AppendRulesState {
  final List<int> indices;
  final List<int> selectedIndices;
  final List<Rule> rules;

  const AppendRulesState({
    required this.indices,
    required this.selectedIndices,
    required this.rules,
  });

  AppendRulesState copyWith({
    List<int>? indices,
    List<int>? selectedIndices,
    List<Rule>? rules,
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
    final List<Rule> rules = [];
    final profileId =
        ref.watch(selectedProfileIdProvider).value ??
        sl<ProfileCubit>().state.profileId;
    if (profileId > 0) {
      final subscriptionEntry =
          ref.watch(subscriptionItemsProvider).value?[profileId] ??
          sl<SubscriptionItemCubit>().state.entryOf(profileId);
      // 缓存未命中时触发加载（加载完成后经桥接 provider 触发重算）
      sl<SubscriptionItemCubit>().ensureLoaded(profileId);
      final singBox = subscriptionEntry?.singBox;
      if (singBox == null) {
        rules.clear();
      } else {
        rules.addAll(
          // 生成的 route.rules 为可空列表，缺省视为无规则
          singBox.route.rules?.where((rule) => rule.outbound != null) ?? [],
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
    final profileId = sl<ProfileCubit>().state.profileId;
    if (profileId > 0) {
      sl<ProfileCubit>().select(profileId);
    }
  }
}
