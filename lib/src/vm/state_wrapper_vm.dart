import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'state_wrapper_vm.g.dart';

class StateWrapper {
  StateWrapper({required this.state, required this.profileId});
  ProxyState state;
  int? profileId;

  static const _undefined = Object();

  StateWrapper copyWith({ProxyState? state, Object? profileId = _undefined}) {
    return StateWrapper(
      state: state ?? this.state,
      profileId: identical(profileId, _undefined) ? this.profileId : profileId as int?,
    );
  }
}

@riverpod
class StateWrapperVM extends _$StateWrapperVM {
  @override
  StateWrapper build() {
    final profile = ProfileManager().getSelectedProfile();
    final asyncData = ref.watch(proxyStateStreamProvider);
    return asyncData.when(
      data: (data) {
        return StateWrapper(state: data, profileId: profile?.id);
      },
      loading: () {
        return StateWrapper(state: ProxyState.stopped, profileId: profile?.id);
      },
      error: (error, stack) {
        return StateWrapper(state: ProxyState.unknown, profileId: profile?.id);
      },
    );
  }

  Future<void> onSelectSubscription(int profileId) async {
    state = state.copyWith(profileId: profileId);
    await MergeSingboxConfig.merge();
    if (state.state == ProxyState.started) {
      ref.read(flutterSingBoxProvider).serviceReload();
    }
  }

  Future<void> onDeleteSubscription() async {
    final profile = ProfileManager().getSelectedProfile();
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
      state = state.copyWith(state: ProxyState.stopped, profileId: null);
    }
  }
}
