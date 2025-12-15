import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/ui/vm/profile_detail_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'current_profile_vm.g.dart';

class CurrentProfileState {
  final List<ClientGroup> groups;
  final String? defaultGroup;

  CurrentProfileState({
    this.groups = const [],
    this.defaultGroup,
  });

  CurrentProfileState copyWith({
    required List<ClientGroup> groups,
    String? defaultGroup,
  }) {
    return CurrentProfileState(
      groups: groups,
      defaultGroup: defaultGroup,
    );
  }
}

@riverpod
class CurrentProfileVM extends _$CurrentProfileVM {
  @override
  Future<CurrentProfileState> build() async {
    debugPrint('CurrentProfileVM build: ---------------------');
    final profileDetail = ref.watch(profileDetailVMProvider);
    final List<ClientGroup> allClientGroups = ref.watch(groupStreamProvider).value ??  [];

    final List<ClientGroup> groups = List.empty(growable: true);
    final index = allClientGroups.indexWhere((group) => group.tag == profileDetail.defaultGroup);
    if (index >= 0) {
      groups.add(allClientGroups[index]);
      _setGroups(groups, allClientGroups);
    }
    return CurrentProfileState(
      groups: groups,
      defaultGroup: profileDetail.defaultGroup,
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