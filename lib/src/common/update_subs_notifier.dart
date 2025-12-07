import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'update_subs_notifier.g.dart';
part 'update_subs_notifier.freezed.dart';

class UpdateSubsSate {
  final Map<int, UpdateResult> updateResults;
  UpdateSubsSate({Map<int, UpdateResult>? updateResults})
    : updateResults = Map.unmodifiable(updateResults ?? {});
  UpdateSubsSate copyWith({Map<int, UpdateResult>? updateResults}) {
    return UpdateSubsSate(updateResults: Map.unmodifiable(updateResults ?? this.updateResults));
  }
}

@freezed
class UpdateResult with _$UpdateResult {
  UpdateResult({required this.profileId, required this.status, this.errorMsg});
  final int profileId;
  final UpdateSubsStatus status;
  final String? errorMsg;
}

enum UpdateSubsStatus { loading, success, error }

@riverpod
class UpdateSubsNotifier extends _$UpdateSubsNotifier {
  @override
  UpdateSubsSate build() {
    return UpdateSubsSate();
  }

  Future<void> updateSubscribe(int profileId) async {
    // 1. 设置为 loading状态
    state = state.copyWith(
      updateResults: {
        ...state.updateResults,
        profileId: UpdateResult(profileId: profileId, status: UpdateSubsStatus.loading),
      },
    );
    try {
      // 2. 执行更新
      await RemoteProfileService().importProfile(id: profileId);
      // 3. 设置为 success 状态
      state = state.copyWith(
        updateResults: {
          ...state.updateResults,
          profileId: UpdateResult(profileId: profileId, status: UpdateSubsStatus.success),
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

  void removeUpdateResult(int profileId) {
    final newResults = {...state.updateResults};
    newResults.remove(profileId);
    state = state.copyWith(updateResults: newResults);
  }

  void clearUpdateResults() {
    state = state.copyWith(updateResults: {});
  }
}
