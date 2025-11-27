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

  Future<void> refresh() async {
    final profiles = ProfileManager().getProfiles();
    state = state.copyWith(profiles: profiles);
  }
}