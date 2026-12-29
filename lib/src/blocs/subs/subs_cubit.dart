import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/db/profile_repository.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

part 'subs_state.dart';

/// 订阅列表中枢：profile 列表刷新、选中、删除与批量同步（替代原 SubsVM）。
class SubsCubit extends Cubit<SubsState> {
  SubsCubit() : super(SubsState(profileIds: _readProfileIds()));

  /// 从仓库同步读全部订阅 id（构造前仓库须已 ready，启动链已保证）。
  static List<int> _readProfileIds() =>
      sl<ProfileRepository>().getProfiles().map((e) => e.id).toList();

  /// 重新读取本地 profile 列表（Web 导入等外部添加后刷新 UI）
  void reload() {
    emit(SubsState(profileIds: _readProfileIds()));
  }

  /// 更新全部订阅。[toast] 为假时失败不弹提示条：订阅页上每个条目自己会留一行原因，
  /// 几个订阅一起失败时也不会连着弹几条。
  ///
  /// 全部结束后返回每个订阅成功与否（顺序同订阅列表）。
  ///
  /// 给每一个订阅的这一次更新都登记过结果（见 [SubscriptionItemCubit.claimResult]）：期间从页面
  /// 加入同一个订阅的更新，不再单独说一句。所以调用方必须在全部结束后自己说一句汇总，否则这些
  /// 更新的结果一句也不会告诉。
  Future<List<bool>> syncAll({bool toast = true}) {
    final items = sl<SubscriptionItemCubit>();
    return Future.wait([
      for (final profileId in state.profileIds) _syncClaimed(items, profileId, toast),
    ]);
  }

  static Future<bool> _syncClaimed(SubscriptionItemCubit items, int profileId, bool toast) {
    final done = items.sync(profileId, toast: toast);
    items.claimResult(profileId, done);
    return done;
  }

  void select(int profileId) {
    final profileCubit = sl<ProfileCubit>();
    if (profileCubit.state.profileId == profileId) return;
    profileCubit.select(profileId);
    emit(state.copyWith(profileIds: state.profileIds));
  }

  /// 删除订阅：行删除后同步清理条目缓存；删的是选中项则交由
  /// [ProfileCubit.deleteSelected] 处理顺延与内核重载。
  Future<void> delete(int profileId) async {
    final profileCubit = sl<ProfileCubit>();
    final needUpdate = profileCubit.state.profileId == profileId;
    await sl<ProfileRepository>().deleteProfile(profileId);
    // 同步清理订阅条目缓存，避免已删除 profile 的条目残留
    sl<SubscriptionItemCubit>().invalidate(profileId);
    if (needUpdate) {
      await profileCubit.deleteSelected();
    }
    // 放在换掉当前订阅以后：在那之前连着的内核还在用它，界面每秒会再记一次
    SettingsStorage().forgetSelectedOutbounds(profileId);
    emit(
      state.copyWith(
        profileIds: [...state.profileIds]..remove(profileId),
      ),
    );
  }
}
