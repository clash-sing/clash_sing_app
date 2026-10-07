import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/user_agent_util.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'subscription_item_vm.g.dart';

class SubscriptionItemState {
  SubscriptionItemState({required this.profile, required this.singBox, required this.syncStatus});

  final Profile profile;
  final SingBox singBox;
  final SyncStatus syncStatus;

  SubscriptionItemState copyWith({Profile? profile, SingBox? singBox, SyncStatus? syncStatus}) {
    return SubscriptionItemState(
      profile: profile ?? this.profile,
      singBox: singBox ?? this.singBox,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  int? get totalData {
    return profile.userInfo?.total;
  }

  int? get usedData {
    final int? upload = profile.userInfo?.upload;
    final int? download = profile.userInfo?.download;
    if (upload != null || download != null) {
      return (upload ?? 0) + (download ?? 0);
    } else {
      return null;
    }
  }

  double get usedRate {
    if (totalData == null || totalData == 0 || usedData == null) {
      return 0.0;
    }
    return usedData! / totalData!;
  }
}

enum SyncStatus { loading, success, error }

@riverpod
class SubscriptionItemVM extends _$SubscriptionItemVM {
  @override
  Future<SubscriptionItemState> build(int profileId) async {
    final profile = ProfileStorage().getProfile(profileId);
    if (profile == null) {
      throw Exception('Profile $profileId 不存在');
    }
    final singBox = await _getSingBox(profile);
    if (singBox == null) {
      throw Exception('Profile $profileId 无法读取订阅文件');
    }

    return SubscriptionItemState(
      profile: profile,
      singBox: singBox,
      syncStatus: SyncStatus.success,
    );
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

  Future<void> syncSubscription() async {
    state = state.whenData((state) => state.copyWith(syncStatus: SyncStatus.loading));
    try {
      final profile = await ProfileService().importProfile(
        id: state.requireValue.profile.id,
        name: ProfileStorage().getProfile(state.requireValue.profile.id)?.name,
        userAgent: SettingsStorage().userAgent ?? await UserAgentUtil.getDefaultUserAgent(),
      );
      final updatedSingBox = await _getSingBox(profile);
      state = state.whenData(
        (state) => state.copyWith(
          syncStatus: SyncStatus.success,
          profile: profile,
          singBox: updatedSingBox,
        ),
      );
      if (profile.id == ref.read(stateWrapperVMProvider).profileId) {
        ref.read(stateWrapperVMProvider.notifier).onSelectSubscription(profile.id);
      }
    } catch (e) {
      state = state.whenData((state) => state.copyWith(syncStatus: SyncStatus.error));
      // DioException 统一翻译为用户可读提示(如证书校验失败)
      SnackBarUtil.showError(
        e is DioException ? translateSubscriptionError(e) : e.toString(),
      );
    }
  }
}
