
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_detail_vm.g.dart';

class ProfileDetailState {

  ProfileDetailState({
    this.profile,
    this.singBox,
    this.defaultGroup,
  });
  final Profile? profile;
  final SingBox? singBox;
  final String? defaultGroup;

  ProfileDetailState _copyWith({
    Profile? profile,
    SingBox? singBox,
    String? defaultGroup,
  }) {
    return ProfileDetailState(
      profile: profile,
      singBox: singBox,
      defaultGroup: defaultGroup,
    );
  }

}

@riverpod
class ProfileDetailVM extends _$ProfileDetailVM {
  @override
  ProfileDetailState build() {
    return ProfileDetailState();
  }

  Future<void> update({int? profileId}) async {
    if (profileId != null) {
      ProfileManager().setSelectedProfile(profileId);
    }
    final Profile? profile = ProfileManager().getSelectedProfile();
    final SingBox? singBox = await profile?.singBox;
    final defaultGroup = singBox?.route.routeFinal ?? singBox?.outbounds.first.tag;
    state = state._copyWith(
      profile: profile,
      singBox: singBox,
      defaultGroup: defaultGroup,
    );
    // await UsingConfig.create();
    await MergeSingboxConfig.merge();
    if (ref.read(proxyStateStreamProvider).value == ProxyState.started) {
      ref.read(flutterSingBoxProvider).serviceReload();
    }
  }

  void tryReload(int profileId) {
    if (profileId == state.profile?.id) {
      update();
    }
  }

}