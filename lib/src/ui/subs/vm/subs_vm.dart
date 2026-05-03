import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item_vm.dart';
import 'package:clash_sing_app/src/vm/profile_detail_vm.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'subs_vm.g.dart';

class SubsState {
  final List<int> profileIds;

  SubsState({this.profileIds = const []});

  SubsState copyWith({List<int>? profileIds}) {
    return SubsState(profileIds: profileIds ?? this.profileIds);
  }
}

@riverpod
class SubsVM extends _$SubsVM {
  @override
  SubsState build() {
    return SubsState(profileIds: ProfileManager().getProfileIds());
  }

  void refresh() {
    final profileIds = ProfileManager().getProfileIds();
    state = state.copyWith(profileIds: profileIds);
  }

  void syncAll() {
    for (var profileId in state.profileIds) {
      ref.read(subscriptionItemVMProvider(profileId).notifier).syncSubscription();
    }
  }

  void delete(int profileId) {
    bool needUpdate = false;
    if (ProfileManager().getSelectedProfile()?.id == profileId) {
      needUpdate = true;
    }
    ProfileManager().deleteProfile(profileId);
    if (needUpdate) {
      ref.read(profileDetailVMProvider.notifier).update();
    }
    refresh();
  }
}
