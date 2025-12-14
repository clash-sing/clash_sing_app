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
    final defaultGroup = singBox.route.routeFinal ?? singBox.outbounds.first.tag;
    // _watchGroup();
    final List<ClientGroup> allClientGroups = await ref.watch(groupStreamProvider.future);
    final List<ClientGroup> groups = List.empty(growable: true);
    final defaultClientGroup = allClientGroups.firstWhere((group) => group.tag == defaultGroup);
    groups.add(defaultClientGroup);
    _setGroups(groups, allClientGroups);

    return CurrentProfileState(
      profile: profile,
      singBox: singBox,
      defaultGroup: defaultGroup,
      groups: groups,
    );
  }

  void _watchGroup() {
    ref.watch(groupStreamProvider).when(
      data: (data) {
        if (state.hasValue) {
          final List<ClientGroup> groups = List.empty(growable: true);
          final defaultClientGroup = data.firstWhere((group) => group.tag == state.value!.defaultGroup);
          groups.add(defaultClientGroup);
          _setGroups(groups, data);
          state = AsyncData(state.value!.copyWith(groups: groups));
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

  void _setGroups(List<ClientGroup> groups, List<ClientGroup> allGroups) {
    final selectedTag = groups.last.selected;
    final selectedItem = groups.last.items?.firstWhere((item) => item.tag == selectedTag);
    if (selectedItem?.type == OutboundType.selector || selectedItem?.type == OutboundType.urltest) {
      final selectedGroup = allGroups.firstWhere((group) => group.tag == selectedItem!.tag);
      groups.add(selectedGroup);
      // recursive call
      _setGroups(groups, allGroups);
    }
  }

  Future<void> serviceReload() async {
    if (ref.read(proxyStateStreamProvider).value == ProxyState.started) {
      ref.read(flutterSingBoxProvider).serviceReload();
    }
    ref.invalidateSelf();
  }

  void selectOutbound(String groupTag, String outboundTag) async {
    ref.read(flutterSingBoxProvider).selectOutbound(groupTag: groupTag, outboundTag: outboundTag);
    ref.invalidateSelf();
  }

}