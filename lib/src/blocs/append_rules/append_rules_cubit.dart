import 'dart:async';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/data/models/append_rule.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/append_rule_storage.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'append_rules_state.dart';

/// 追加规则页面中枢：本地规则索引 + 订阅原始规则（替代原 AppendRulesVm）。
class AppendRulesCubit extends Cubit<AppendRulesState> {
  final ProfileCubit _profileCubit;
  final SubscriptionItemCubit _subscriptionItemCubit;
  final List<StreamSubscription<dynamic>> _subs = [];

  AppendRulesCubit({
    ProfileCubit? profileCubit,
    SubscriptionItemCubit? subscriptionItemCubit,
  }) : _profileCubit = profileCubit ?? sl<ProfileCubit>(),
       _subscriptionItemCubit =
           subscriptionItemCubit ?? sl<SubscriptionItemCubit>(),
       super(
         AppendRulesState(
           indices: AppendRuleStorage().allIndices(),
           selectedIndices: const [],
           rules: const [],
         ),
       ) {
    _subs.add(_profileCubit.stream.listen((_) => refresh()));
    _subs.add(_subscriptionItemCubit.stream.listen((_) => refresh()));
    refresh();
  }

  void refresh() {
    final profileId = _profileCubit.state.profileId;
    final rules = <Rule>[];
    if (profileId > 0) {
      _subscriptionItemCubit.ensureLoaded(profileId);
      final singBox = _subscriptionItemCubit.state.entryOf(profileId)?.singBox;
      if (singBox != null) {
        // 生成的 route.rules 为可空列表，缺省视为无规则
        rules.addAll(
          singBox.route.rules?.where((rule) => rule.outbound != null) ?? [],
        );
      }
    }
    emit(
      state.copyWith(
        indices: AppendRuleStorage().allIndices(),
        rules: rules,
      ),
    );
  }

  void toggle(AppendRule rule) {
    final newSelectedIndices = [...state.selectedIndices];
    if (newSelectedIndices.contains(rule.index)) {
      newSelectedIndices.remove(rule.index);
    } else {
      newSelectedIndices.add(rule.index);
    }
    emit(state.copyWith(selectedIndices: newSelectedIndices));
  }

  void deleteSelected() {
    if (state.selectedIndices.isEmpty) return;
    AppendRuleStorage().delete(state.selectedIndices);
    emit(
      state.copyWith(
        indices: AppendRuleStorage().allIndices(),
        selectedIndices: const [],
      ),
    );
  }

  void afterAdd(AppendRule rule) {
    final newSelectedIndices = [...state.indices];
    newSelectedIndices.insert(0, rule.index);
    emit(state.copyWith(indices: newSelectedIndices));
  }

  void selectAll() {
    emit(state.copyWith(selectedIndices: state.indices));
  }

  void deselectAll() {
    emit(state.copyWith(selectedIndices: const []));
  }

  Future<void> applyAppendRules() async {
    final profileId = _profileCubit.state.profileId;
    if (profileId > 0) {
      await _profileCubit.select(profileId);
    }
  }

  @override
  Future<void> close() async {
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    return super.close();
  }
}
