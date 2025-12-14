import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_profile_vm.g.dart';

class CurrentProfileState {
  final Profile profile;
  final SingBox singBox;
  final String defaultGroup;
  final List<ClientGroup> groups;

  CurrentProfileState({
    required this.profile,
    required this.singBox,
    required this.defaultGroup,
    this.groups = const [],
  });

  CurrentProfileState copyWith({
    Profile? profile,
    SingBox? singBox,
    String? defaultGroup,
    List<ClientGroup>? groups,
  }) {
    return CurrentProfileState(
      profile: profile ?? this.profile,
      singBox: singBox ?? this.singBox,
      defaultGroup: defaultGroup ?? this.defaultGroup,
      groups: groups ?? this.groups,
    );
  }
}

@riverpod
class CurrentProfileVM extends _$CurrentProfileVM {
  @override
  Future<CurrentProfileState> build() async {
    debugPrint('CurrentProfileVM build: ---------------------');
    if (ProfileManager().getProfiles().isEmpty) {
      throw Exception('No profile selected');
    }
    final Profile? profile = ProfileManager().getSelectedProfile();
    if (profile == null) {
      throw Exception('No profile selected');
    }
    final SingBox? singBox = await profile.singBox;
    if (singBox == null) {
      throw Exception('No sing-box selected');
    }
    _watchGroup();
    return CurrentProfileState(
      profile: profile,
      singBox: singBox,
      defaultGroup: singBox.route.routeFinal ?? singBox.outbounds.first.tag,
    );
  }

  void _watchGroup() {
    ref.watch(groupStreamProvider).when(
      data: (data) {
        for (final group in data) {
          debugPrint('CurrentProfileVM groupStreamProvider: ${group.tag}');
        }
        if (state.hasValue) {
          state = AsyncData(state.value!.copyWith(groups: data));
        }
      },
      error: (error, stackTrace) {
        debugPrint('CurrentProfileVM groupStreamProvider: $error, $stackTrace');
      },
      loading: () {
        debugPrint('CurrentProfileVM groupStreamProvider: loading');
      },
    );
  }

  Future<void> serviceReload() async {
    if (ref.read(proxyStateStreamProvider).value == ProxyState.started) {
      ref.read(flutterSingBoxProvider).serviceReload();
    }
    ref.invalidateSelf();
  }

}