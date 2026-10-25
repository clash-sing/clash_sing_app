import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'subs_state.dart';

/// 订阅列表中枢：profile 列表刷新、选中、删除与批量同步（替代原 SubsVM）。
class SubsCubit extends Cubit<SubsState> {
  SubsCubit() : super(SubsState(profileIds: ProfileStorage().getProfileIds()));

  /// 重新读取本地 profile 列表（Web 导入等外部添加后刷新 UI）
  void reload() {
    emit(SubsState(profileIds: ProfileStorage().getProfileIds()));
  }

  void syncAll() {
    for (final profileId in state.profileIds) {
      sl<SubscriptionItemCubit>().sync(profileId);
    }
  }

  void select(int profileId) {
    final profileCubit = sl<ProfileCubit>();
    if (profileCubit.state.profileId == profileId) return;
    profileCubit.select(profileId);
    emit(state.copyWith(profileIds: state.profileIds));
  }

  void delete(int profileId) {
    final profileCubit = sl<ProfileCubit>();
    final needUpdate = profileCubit.state.profileId == profileId;
    ProfileStorage().deleteProfile(profileId);
    // 同步清理订阅条目缓存，避免已删除 profile 的条目残留
    sl<SubscriptionItemCubit>().invalidate(profileId);
    if (needUpdate) {
      profileCubit.deleteSelected();
    }
    emit(
      state.copyWith(
        profileIds: [...state.profileIds]..remove(profileId),
      ),
    );
  }
}
