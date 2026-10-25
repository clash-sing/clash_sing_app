import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'dart:convert';
import 'dart:io';

part 'subscription_item_state.dart';

/// 订阅条目中枢：按 profileId 缓存 Profile + SingBox，替代原 family provider
/// `subscriptionItemVMProvider(profileId)`。跨页共享同一缓存。
class SubscriptionItemCubit extends Cubit<SubscriptionItemsState> {
  SubscriptionItemCubit() : super(const SubscriptionItemsState());

  final Set<int> _loading = {};

  /// 首次需要时加载；已加载或加载中的 profileId 直接跳过。
  Future<void> ensureLoaded(int profileId) async {
    if (state.entryOf(profileId) != null || _loading.contains(profileId)) {
      return;
    }
    await _load(profileId);
  }

  Future<void> _load(int profileId) async {
    _loading.add(profileId);
    _put(
      profileId,
      SubscriptionItemEntry(
        syncStatus: SyncStatus.loading,
        isLoading: true,
      ),
    );
    try {
      final profile = ProfileStorage().getProfile(profileId);
      if (profile == null) {
        throw Exception('Profile $profileId 不存在');
      }
      final singBox = await _getSingBox(profile);
      if (singBox == null) {
        throw Exception('Profile $profileId 无法读取订阅文件');
      }
      _put(
        profileId,
        SubscriptionItemEntry(
          profile: profile,
          singBox: singBox,
          syncStatus: SyncStatus.success,
        ),
      );
    } catch (e) {
      _put(
        profileId,
        SubscriptionItemEntry(
          syncStatus: SyncStatus.error,
          error: e.toString(),
        ),
      );
    } finally {
      _loading.remove(profileId);
    }
  }

  Future<SingBox?> _getSingBox(Profile profile) async {
    final file = File(profile.typed.path);
    if (!await file.exists()) {
      return null;
    } else {
      final content = await file.readAsString();
      Map<String, dynamic> map = jsonDecode(content);
      return SingBox.fromJson(map);
    }
  }

  /// 重新导入订阅：成功后刷新缓存；当前选中订阅则触发配置合并与内核重载。
  Future<void> sync(int profileId) async {
    await ensureLoaded(profileId);
    final entry = state.entryOf(profileId);
    final profile = entry?.profile;
    if (profile == null) return;

    _put(profileId, entry!.copyWith(syncStatus: SyncStatus.loading));
    try {
      final updatedProfile = await ProfileService().importProfile(
        id: profile.id,
        name: ProfileStorage().getProfile(profile.id)?.name,
        userAgent: SettingsStorage().userAgent,
      );
      final updatedSingBox = await _getSingBox(updatedProfile);
      _put(
        profileId,
        SubscriptionItemEntry(
          profile: updatedProfile,
          singBox: updatedSingBox,
          syncStatus: SyncStatus.success,
        ),
      );
      final profileCubit = sl<ProfileCubit>();
      if (updatedProfile.id == profileCubit.state.profileId) {
        profileCubit.select(updatedProfile.id);
      }
    } catch (e) {
      _put(profileId, entry.copyWith(syncStatus: SyncStatus.error));
      // DioException 统一翻译为用户可读提示（如证书校验失败）
      SnackBarUtil.showError(
        e is DioException ? translateSubscriptionError(e) : e.toString(),
      );
    }
  }

  /// 删除订阅后清理缓存（避免已删除 profile 的条目残留）。
  void invalidate(int profileId) {
    final items = Map<int, SubscriptionItemEntry>.from(state.items)..remove(profileId);
    emit(SubscriptionItemsState(items: items));
  }

  void _put(int profileId, SubscriptionItemEntry entry) {
    emit(
      SubscriptionItemsState(
        items: {...state.items, profileId: entry},
      ),
    );
  }
}
