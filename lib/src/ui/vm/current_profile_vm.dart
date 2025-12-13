import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_profile_vm.g.dart';

class CurrentProfileState {
  final Profile? profile;
  final SingBox? singBox;

  CurrentProfileState({
    this.profile,
    this.singBox,
  });

  CurrentProfileState copyWith({
    Profile? profile,
    SingBox? singBox,
  }) {
    return CurrentProfileState(
      profile: profile,
      singBox: singBox,
    );
  }
}

@riverpod
class CurrentProfileVM extends _$CurrentProfileVM {
  @override
  CurrentProfileState build() {
    debugPrint('CurrentProfileVM build: ---------------------');
    return CurrentProfileState();
  }

  Future<void> refresh() async {
    if (ref.read(proxyStateStreamProvider).value == ProxyState.started) {
      ref.read(flutterSingBoxProvider).serviceReload();
    }
    final profile = ProfileManager().getSelectedProfile();
    final SingBox? singBox = await profile?.singBox;
    state = state.copyWith(
      profile: profile,
      singBox: singBox,
    );
  }

}