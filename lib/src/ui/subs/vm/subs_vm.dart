import 'package:clash_sing_app/src/ui/vm/profile_detail_vm.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'subs_vm.g.dart';

class SubsState {
  final List<Profile> profiles;

  SubsState({
    this.profiles = const [],
  });

  SubsState copyWith({
    List<Profile>? profiles,
  }) {
    return SubsState(
      profiles: profiles ?? this.profiles,
    );
  }
}

@riverpod
class SubsVM extends _$SubsVM {
  @override
  SubsState build() {
    return SubsState();
  }

  void refresh() {
    final profiles = ProfileManager().getProfiles();
    state = state.copyWith(profiles: profiles);
  }

  void delete(int profileId) {
    bool needUpdate = false;
    if (ProfileManager().getSelectedProfile()?.id == profileId) {
      needUpdate = true;
    }
    ProfileManager().deleteProfile(profileId);
    refresh();
    if (needUpdate) {
      ref.read(profileDetailVMProvider.notifier).update();
    }
  }
}