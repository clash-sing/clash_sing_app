import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'state_wrapper_vm.g.dart';

class StateWrapper {
  StateWrapper({required this.state, required this.profileId});
  ProxyState state;
  int profileId;

  bool get hasProfile => profileId > 0;

  StateWrapper copyWith({ProxyState? state, int? profileId}) {
    return StateWrapper(state: state ?? this.state, profileId: profileId ?? this.profileId);
  }

  // static const _undefined = Object();
  // StateWrapper copyWith({ProxyState? state, Object? profileId = _undefined}) {
  //   return StateWrapper(
  //     state: state ?? this.state,
  //     profileId: identical(profileId, _undefined) ? this.profileId : profileId as int?,
  //   );
  // }
}

@riverpod
class StateWrapperVM extends _$StateWrapperVM {
  @override
  StateWrapper build() {
    final profile = ProfileStorage().getSelectedProfile();
    final asyncData = ref.watch(proxyStateStreamProvider);
    return asyncData.when(
      data: (data) {
        return StateWrapper(state: data, profileId: profile?.id ?? 0);
      },
      loading: () {
        return StateWrapper(state: ProxyState.stopped, profileId: profile?.id ?? 0);
      },
      error: (error, stack) {
        return StateWrapper(state: ProxyState.stopped, profileId: profile?.id ?? 0);
      },
    );
  }

  Future<void> onSelectSubscription(int profileId) async {
    ProfileStorage().setSelectedProfile(profileId);
    state = state.copyWith(profileId: profileId);
    await MergeSingboxConfig.merge();
    if (state.state == ProxyState.started) {
      ref.read(flutterSingBoxProvider).serviceReload();
    }
  }

  Future<void> onDeleteSubscription() async {
    final profile = ProfileStorage().getSelectedProfile();
    if (profile != null) {
      await MergeSingboxConfig.merge();
      if (state.state == ProxyState.started) {
        ref.read(flutterSingBoxProvider).serviceReload();
      }
      state = state.copyWith(profileId: profile.id);
    } else {
      if (state.state == ProxyState.started) {
        ref.read(flutterSingBoxProvider).stopVpn();
      }
      state = state.copyWith(state: ProxyState.stopped, profileId: 0);
    }
  }
}
