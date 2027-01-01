import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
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
  Future<List<bool>> syncAll({bool toast = true}) async {
    final items = sl<SubscriptionItemCubit>();
    // 下载按开始的先后一个一个来（见 withDownloadPolicy）。都先读好，免得已经读好的排到前面
    await Future.wait(state.profileIds.map(items.ensureLoaded));
    final ids = state.profileIds;
    // 连着时当前订阅放到最后：它的新内容会让内核重启，正在下载的另一个会中断
    final last = sl<VpnBloc>().state.kernelActive ? sl<ProfileCubit>().state.profileId : null;
    final done = {
      for (final id in ids)
        if (id != last) id: _syncClaimed(items, id, toast),
      if (last != null && ids.contains(last)) last: _syncClaimed(items, last, toast),
    };
    return Future.wait([for (final id in ids) done[id]!]);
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
