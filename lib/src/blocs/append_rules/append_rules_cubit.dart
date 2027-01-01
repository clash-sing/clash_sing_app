import 'dart:async';

import 'package:clash_sing_app/src/blocs/append_rules/rule_applier.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/append_rule_repository.dart';
import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:clash_sing_app/src/utils/rule_source.dart';
import 'package:clash_sing_app/src/utils/rule_target.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'append_rules_state.dart';

/// 追加规则页面中枢：全局层与每订阅层共用同一套页面组件，仅数据域不同。
/// [profileId] 为 null 即全局域，否则为对应订阅层（替代原 AppendRulesVm）。
class AppendRulesCubit extends Cubit<AppendRulesState> {
  final ProfileCubit _profileCubit;
  final SubscriptionItemCubit _subscriptionItemCubit;
  final AppendRuleRepository _repository;
  final List<StreamSubscription<dynamic>> _subs = [];
  final RuleApplier _applier;

  /// 数据域归属：null = 全局层，否则为对应订阅层。
  final int? profileId;

  AppendRulesCubit({
    this.profileId,
    ProfileCubit? profileCubit,
    SubscriptionItemCubit? subscriptionItemCubit,
    AppendRuleRepository? repository,
    VpnBloc? vpnBloc,
  }) : _profileCubit = profileCubit ?? sl<ProfileCubit>(),
       _subscriptionItemCubit =
           subscriptionItemCubit ?? sl<SubscriptionItemCubit>(),
       _repository = repository ?? sl<AppendRuleRepository>(),
       _applier = RuleApplier.of(
         profileCubit ?? sl<ProfileCubit>(),
         vpnBloc ?? (sl.isRegistered<VpnBloc>() ? sl<VpnBloc>() : null),
       ),
       super(const AppendRulesState(entries: [], originalRules: [])) {
    _subs.add(_profileCubit.stream.listen((_) => refresh()));
    _subs.add(_subscriptionItemCubit.stream.listen((_) => refresh()));
    refresh();
    if (profileId != null && _defaultRules == null) unawaited(_loadDefaultRules());
  }

  /// App 默认规则，用来判断配置里的规则是谁的。读到之前是 null。
  List<Rule>? _defaultRules = loadedDefaultRules;

  Future<void> _loadDefaultRules() async {
    _defaultRules = await appDefaultRules();
    if (!isClosed) refresh();
  }

  /// 本域规则行（仓库同步读，position 升序）。
  List<AppendRuleEntry> _domainEntries() => profileId == null
      ? _repository.globalRules()
      : _repository.rulesOf(profileId!);

  void refresh() {
    // 对照区：仅订阅规则页展示本订阅配置自带的规则；
    // 全局规则页只展示全局附加规则，不得回退到「当前选中订阅」的默认规则。
    final currentProfileId = profileId;
    final originalRules = <Rule>[];
    var appDefault = false;
    RuleGroups? groups;
    final defaultRules = _defaultRules;
    if (currentProfileId != null) {
      _subscriptionItemCubit.ensureLoaded(currentProfileId);
      final singBox =
          _subscriptionItemCubit.state.entryOf(currentProfileId)?.singBox;
      if (singBox != null) groups = RuleGroups.of(singBox);
      // 还不知道规则是谁的就先不列，免得标题先写错再改
      if (singBox != null && defaultRules != null) {
        // 生成的 route.rules 为可空列表，缺省视为无规则
        originalRules.addAll(
          singBox.route.rules?.where((rule) => rule.outbound != null) ?? [],
        );
        appDefault = areAppDefaultRules(singBox.route.rules ?? const [], defaultRules);
      }
    }
    emit(
      state.copyWith(
        entries: _domainEntries(),
        originalRules: originalRules,
        appDefault: appDefault,
        groups: () => groups,
      ),
    );
  }

  /// 删一条规则，删完自动生效。
  Future<void> deleteOne(int id) async {
    await _repository.delete([id]);
    // 页面可能已经关了：不再更新界面，但改动照常生效
    if (!isClosed) {
      // 保持页面上现有的顺序（手机上刚加的在最上面），只去掉这一条
      emit(state.copyWith(entries: state.entries.where((e) => e.id != id).toList()));
    }
    applyAppendRules();
  }

  /// 一次删掉几条规则：写一次库，生效一次。
  Future<void> deleteMany(Iterable<int> ids) async {
    final gone = ids.toSet();
    if (gone.isEmpty) return;
    await _repository.delete(gone.toList());
    if (!isClosed) {
      emit(state.copyWith(entries: state.entries.where((e) => !gone.contains(e.id)).toList()));
    }
    applyAppendRules();
  }

  /// 改一条规则的去向，改完自动生效。
  Future<void> setTarget(int id, String target) async {
    await _repository.updateTarget(id, target);
    if (!isClosed) {
      final fresh = _domainEntries();
      emit(
        state.copyWith(
          // 保持页面上现有的顺序，只换这一条
          entries: [
            for (final e in state.entries)
              if (e.id == id) fresh.firstWhere((n) => n.id == id, orElse: () => e) else e,
          ],
        ),
      );
    }
    applyAppendRules();
  }

  /// 把刚加好的一条放进列表。
  ///
  /// [atEnd] 为 false 时放在最上面（下次进入页面恢复 position 升序）；为 true 时放在最后，
  /// 也就是它在本层生效的位置（position 是本层最大 +1），和下次进入页面时的顺序一样。
  void afterAdd(AppendRuleEntry entry, {bool atEnd = false}) {
    // 规则落库时这一页可能已经关了（见 AddRuleInline）：列表不用更新，生效仍由调用方去做
    if (isClosed) return;
    final rest = state.entries.where((e) => e.id != entry.id);
    emit(state.copyWith(entries: atEnd ? [...rest, entry] : [entry, ...rest]));
  }

  /// 本域的规则是不是在当前配置里：全局规则，或者当前选中订阅的规则。
  bool get _inEffect => profileId == null || profileId == _profileCubit.state.profileId;

  /// 让本域的改动生效：未连接时自动生效；已连接时只写进配置，等用户点「重新连接」。
  /// 细节见 [RuleApplier]。
  ///
  /// 本域是某个订阅、而它不是当前选中的订阅时什么都不做：它的规则不在当前配置里。
  /// 下次选中那个订阅时自然会带上。
  void applyAppendRules() {
    if (_inEffect) _applier.request();
  }

  /// 有改动要重新连接才生效（只对在当前配置里的数据域有意义）。
  ValueListenable<bool> get pendingReconnect => _inEffect ? _applier.pending : _never;
  static final ValueNotifier<bool> _never = ValueNotifier(false);

  /// 用户点了「重新连接」。
  Future<void> reconnect() => _applier.reconnect();

  @override
  Future<void> close() async {
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    return super.close();
  }
}
