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
    return CurrentProfileState();
  }

  Future<void> refresh() async {
    final profile = ProfileManager().getSelectedProfile();
    final SingBox? singBox = await profile?.singBox;
    state = state.copyWith(
      profile: profile,
      singBox: singBox,
    );
  }

}