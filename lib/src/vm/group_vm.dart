import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/bloc_bridge_providers.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item_vm.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'group_vm.g.dart';

class GroupState {
  final List<ClientGroup> groups;
  final String? defaultGroup;

  GroupState({this.groups = const [], this.defaultGroup});

  GroupState copyWith({required List<ClientGroup> groups, String? defaultGroup}) {
    return GroupState(groups: groups, defaultGroup: defaultGroup);
  }
}

@riverpod
class GroupVM extends _$GroupVM {
  @override
  GroupState build() {
    final proxyState =
        ref.watch(vpnProxyStateProvider).value ?? sl<VpnBloc>().state.proxyState;
    final profileId =
        ref.watch(selectedProfileIdProvider).value ??
        sl<ProfileCubit>().state.profileId;
    if (proxyState is! ProxyStarted || profileId <= 0) {
      return GroupState(groups: [], defaultGroup: null);
    }
    final subscriptionItemState = ref
        .watch(subscriptionItemVMProvider(profileId))
        .value;
    if (subscriptionItemState == null) {
      return GroupState(groups: [], defaultGroup: null);
    }
    final List<ClientGroup> allClientGroups = ref.watch(groupStreamProvider).value ?? [];
    final List<ClientGroup> groups = List.empty(growable: true);
    final index = allClientGroups.indexWhere(
      (group) => group.tag == subscriptionItemState.singBox.defaultGroup,
    );
    if (index >= 0) {
      groups.add(allClientGroups[index]);
      _setGroups(groups, allClientGroups);
    }
    return GroupState(groups: groups, defaultGroup: subscriptionItemState.singBox.defaultGroup);
  }

  void _setGroups(List<ClientGroup> groups, List<ClientGroup> allGroups) {
    final selectedTag = groups.last.selected;
    final index = groups.last.items?.indexWhere((item) => item.tag == selectedTag) ?? -1;
    if (index >= 0) {
      final selectedItem = groups.last.items?[index];
      if (selectedItem?.type == OutboundType.selector ||
          selectedItem?.type == OutboundType.urltest) {
        final selectedGroup = allGroups.firstWhere((group) => group.tag == selectedItem!.tag);
        groups.add(selectedGroup);
        // recursive call
        _setGroups(groups, allGroups);
      }
    }
  }

  void selectOutbound(String groupTag, String outboundTag) {
    ref.read(flutterSingBoxProvider).selectOutbound(groupTag: groupTag, outboundTag: outboundTag);
    final index = state.groups.indexWhere((group) => group.tag == groupTag);
    if (index >= 0) {
      final item = state.groups[index].items?.firstWhere((item) => item.tag == outboundTag);
      if (item?.type == OutboundType.selector || item?.type == OutboundType.urltest) {
        if (state.groups.last.tag != outboundTag) {
          ref
              .read(flutterSingBoxProvider)
              .setGroupExpand(groupTag: state.groups.last.tag, isExpand: false);
          ref.read(flutterSingBoxProvider).setGroupExpand(groupTag: outboundTag, isExpand: true);
        }
      } else {
        if (state.groups.last.tag != groupTag) {
          ref
              .read(flutterSingBoxProvider)
              .setGroupExpand(groupTag: state.groups.last.tag, isExpand: false);
          ref.read(flutterSingBoxProvider).setGroupExpand(groupTag: groupTag, isExpand: true);
        }
      }
    }
  }

  void testGroup({String? groupTag}) {
    ref.read(flutterSingBoxProvider).urlTest(groupTag: groupTag ?? state.defaultGroup!);
  }
}
