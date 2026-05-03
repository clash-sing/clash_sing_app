import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/utils/merge_singbox_config.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'profile_detail_vm.g.dart';

@Deprecated('Use StateWrapperVM instead')
class ProfileDetailState {
  ProfileDetailState({this.profile, this.singBox});
  final Profile? profile;
  final SingBox? singBox;

  ProfileDetailState _copyWith({Profile? profile, SingBox? singBox}) {
    return ProfileDetailState(profile: profile, singBox: singBox);
  }
}

@Deprecated('Use StateWrapperVM instead')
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
    SingBox? singBox;
    if (profile != null) {
      singBox = await _getSingBox(profile);
    }
    state = state._copyWith(profile: profile, singBox: singBox);
    // await UsingConfig.create();
    await MergeSingboxConfig.merge();
    if (ref.read(proxyStateStreamProvider).value == ProxyState.started) {
      ref.read(flutterSingBoxProvider).serviceReload();
    }
  }

  Future<SingBox?> _getSingBox(Profile profile) async {
    final file = File(profile.typed.path);
    if (!await file.exists()) {
      return null;
    } else {
      final content = await file.readAsString();
      Map<String, dynamic> map = jsonDecode(content);
      return SingBox.fromJson(map);
    }
  }

  void tryReload(int profileId) {
    if (profileId == state.profile?.id) {
      update();
    }
  }
}
