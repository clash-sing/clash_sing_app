import 'package:clash_sing_app/src/ui/vm/profile_detail_vm.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'update_subs_vm.g.dart';
part 'update_subs_vm.freezed.dart';

class UpdateSubsSate {
  final Map<int, UpdateResult> updateResults;
  UpdateSubsSate({Map<int, UpdateResult>? updateResults})
    : updateResults = Map.unmodifiable(updateResults ?? {});
  UpdateSubsSate copyWith({Map<int, UpdateResult>? updateResults}) {
    return UpdateSubsSate(
      updateResults: Map.unmodifiable(updateResults ?? this.updateResults),
    );
  }
}

enum UpdateSubsStatus { loading, success, error }

@freezed
abstract class UpdateResult with _$UpdateResult {
  const factory UpdateResult({
    required int profileId,
    required UpdateSubsStatus status,
    String? errorMsg,
  }) = _UpdateResult;
}

@riverpod
class UpdateSubsVM extends _$UpdateSubsVM {
  @override
  UpdateSubsSate build() {
    return UpdateSubsSate();
  }

  Future<void> updateAllSubscribes() async {
    // 1. 获取所有订阅
    final profiles = ProfileManager().getProfiles().where(
      (profile) => profile.typed.type == ProfileType.remote,
    );
    final futures = profiles
        .map((profile) => updateSubscribe(profile.id))
        .toList();
    // 3. 等待所有 Future 完成
    await Future.wait(futures);
  }

  Future<void> updateSubscribe(int profileId) async {
    // 1. 设置为 loading状态
    state = state.copyWith(
      updateResults: {
        ...state.updateResults,
        profileId: UpdateResult(
          profileId: profileId,
          status: UpdateSubsStatus.loading,
        ),
      },
    );
    try {
      // 2. 执行更新
      await ProfileService().importProfile(id: profileId);
      ref.read(profileDetailVMProvider.notifier).tryReload(profileId);
      // 3. 设置为 success 状态
      state = state.copyWith(
        updateResults: {
          ...state.updateResults,
          profileId: UpdateResult(
            profileId: profileId,
            status: UpdateSubsStatus.success,
          ),
        },
      );
    } catch (e) {
      // 4. 设置为 error 状态
      state = state.copyWith(
        updateResults: {
          ...state.updateResults,
          profileId: UpdateResult(
            profileId: profileId,
            status: UpdateSubsStatus.error,
            errorMsg: e.toString(),
          ),
        },
      );
    }
  }

  void removeErrorMsg(int profileId) {
    state = state.copyWith(
      updateResults: {
        ...state.updateResults,
        profileId: UpdateResult(
          profileId: profileId,
          status: UpdateSubsStatus.error,
          errorMsg: null,
        ),
      },
    );
  }
}
