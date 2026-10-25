import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item_vm.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'subs_vm.g.dart';

class SubsState {
  final List<int> profileIds;

  SubsState({this.profileIds = const []});

  SubsState copyWith({List<int>? profileIds}) {
    return SubsState(profileIds: profileIds ?? this.profileIds);
  }
}

@riverpod
class SubsVM extends _$SubsVM {
  @override
  SubsState build() {
    return SubsState(profileIds: ProfileStorage().getProfileIds());
  }

  @Deprecated('Use onDeleteSubscription instead')
  void refresh() {
    final profileIds = ProfileStorage().getProfileIds();
    state = state.copyWith(profileIds: profileIds);
  }

  /// 重新读取本地 profile 列表（Web 导入等外部添加后刷新 UI）
  void reload() {
    state = state.copyWith(profileIds: ProfileStorage().getProfileIds());
  }

  void syncAll() {
    for (var profileId in state.profileIds) {
      ref.read(subscriptionItemVMProvider(profileId).notifier).syncSubscription();
    }
  }

  void select(int profileId) {
    final profileCubit = sl<ProfileCubit>();
    if (profileCubit.state.profileId == profileId) {
      return;
    }
    profileCubit.select(profileId);
    state = state.copyWith(profileIds: state.profileIds);
  }

  void delete(int profileId) {
    final profileCubit = sl<ProfileCubit>();
    bool needUpdate = false;
    if (profileCubit.state.profileId == profileId) {
      needUpdate = true;
    }
    ProfileStorage().deleteProfile(profileId);
    if (needUpdate) {
      profileCubit.deleteSelected();
    }
    state = state.copyWith(profileIds: state.profileIds..remove(profileId));
  }
}
