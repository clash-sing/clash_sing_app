import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/vm/state_wrapper_vm.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'subscription_item_vm.g.dart';

class SubscriptionItemState {
  SubscriptionItemState({
    required this.profile,
    required this.singBox,
    required this.syncStatus,
    this.totalData,
    this.usedData,
  });

  final Profile profile;
  final SingBox singBox;
  final SyncStatus syncStatus;
  final int? totalData;
  final int? usedData;

  SubscriptionItemState copyWith({
    Profile? profile,
    SingBox? singBox,
    SyncStatus? syncStatus,
    int? totalData,
    int? usedData,
  }) {
    return SubscriptionItemState(
      profile: profile ?? this.profile,
      singBox: singBox ?? this.singBox,
      syncStatus: syncStatus ?? this.syncStatus,
      totalData: totalData ?? this.totalData,
      usedData: usedData ?? this.usedData,
    );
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
    final profile = ProfileManager().getProfile(profileId);
    if (profile == null) {
      throw Exception('Profile $profileId 不存在');
    }
    final singBox = await _getSingBox(profile);
    if (singBox == null) {
      throw Exception('Profile $profileId 无法读取订阅文件');
    }

    final int? upload = profile.userInfo?.upload;
    final int? download = profile.userInfo?.download;
    int? usedData;
    if (upload != null || download != null) {
      usedData = (upload ?? 0) + (download ?? 0);
    }
    return SubscriptionItemState(
      profile: profile,
      singBox: singBox,
      syncStatus: SyncStatus.success,
      totalData: profile.userInfo?.total,
      usedData: usedData,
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
      final profile = await ProfileService().importProfile(id: state.requireValue.profile.id);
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
      SnackBarUtil.showError(e.toString());
    }
  }
}
