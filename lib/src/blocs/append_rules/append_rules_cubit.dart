import 'dart:async';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'append_rules_state.dart';

/// 追加规则页面中枢：全局层与每订阅层共用同一套页面组件，仅数据域不同。
/// [profileId] 为 null 即全局域，否则为对应订阅层（替代原 AppendRulesVm）。
class AppendRulesCubit extends Cubit<AppendRulesState> {
  final ProfileCubit _profileCubit;
  final SubscriptionItemCubit _subscriptionItemCubit;
  final AppendRuleRepository _repository;
  final List<StreamSubscription<dynamic>> _subs = [];

  /// 数据域归属：null = 全局层，否则为对应订阅层。
  final int? profileId;

  AppendRulesCubit({
    this.profileId,
    ProfileCubit? profileCubit,
    SubscriptionItemCubit? subscriptionItemCubit,
    AppendRuleRepository? repository,
  }) : _profileCubit = profileCubit ?? sl<ProfileCubit>(),
       _subscriptionItemCubit =
           subscriptionItemCubit ?? sl<SubscriptionItemCubit>(),
       _repository = repository ?? sl<AppendRuleRepository>(),
       super(
         const AppendRulesState(
           entries: [],
           selectedIds: [],
           originalRules: [],
         ),
       ) {
    _subs.add(_profileCubit.stream.listen((_) => refresh()));
    _subs.add(_subscriptionItemCubit.stream.listen((_) => refresh()));
    refresh();
  }

  /// 本域规则行（仓库同步读，position 升序）。
  List<AppendRuleEntry> _domainEntries() => profileId == null
      ? _repository.globalRules()
      : _repository.rulesOf(profileId!);

  void refresh() {
    // 对照区订阅原始规则：仅订阅规则页展示本订阅原始规则；
    // 全局规则页只展示全局附加规则，不得回退到「当前选中订阅」的默认规则。
    final currentProfileId = profileId;
    final originalRules = <Rule>[];
    if (currentProfileId != null) {
      _subscriptionItemCubit.ensureLoaded(currentProfileId);
      final singBox =
          _subscriptionItemCubit.state.entryOf(currentProfileId)?.singBox;
      if (singBox != null) {
        // 生成的 route.rules 为可空列表，缺省视为无规则
        originalRules.addAll(
          singBox.route.rules?.where((rule) => rule.outbound != null) ?? [],
        );
      }
    }
    emit(
      state.copyWith(
        entries: _domainEntries(),
        originalRules: originalRules,
      ),
    );
  }

  void toggle(AppendRuleEntry entry) {
    final newSelectedIds = [...state.selectedIds];
    if (newSelectedIds.contains(entry.id)) {
      newSelectedIds.remove(entry.id);
    } else {
      newSelectedIds.add(entry.id);
    }
    emit(state.copyWith(selectedIds: newSelectedIds));
  }

  Future<void> deleteSelected() async {
    if (state.selectedIds.isEmpty) return;
    await _repository.delete(state.selectedIds);
    emit(
      state.copyWith(
        entries: _domainEntries(),
        selectedIds: const [],
      ),
    );
  }

  void afterAdd(AppendRuleEntry entry) {
    // 与旧实现一致：新增行置顶展示（下次进入页面恢复 position 升序）
    emit(
      state.copyWith(
        entries: [entry, ...state.entries.where((e) => e.id != entry.id)],
      ),
    );
  }

  void selectAll() {
    emit(
      state.copyWith(selectedIds: state.entries.map((e) => e.id).toList()),
    );
  }

  void deselectAll() {
    emit(state.copyWith(selectedIds: const []));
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
