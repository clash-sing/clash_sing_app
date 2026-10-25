import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/bloc_bridge_providers.dart';
import 'package:clash_sing_app/src/injection.dart';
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
    final subscriptionEntry =
        ref.watch(subscriptionItemsProvider).value?[profileId] ??
        sl<SubscriptionItemCubit>().state.entryOf(profileId);
    // 缓存未命中时触发加载（加载完成后经桥接 provider 触发重算）
    sl<SubscriptionItemCubit>().ensureLoaded(profileId);
    final singBox = subscriptionEntry?.singBox;
    if (singBox == null) {
      return GroupState(groups: [], defaultGroup: null);
    }
    final List<ClientGroup> allClientGroups =
        ref.watch(vpnGroupsProvider).value ?? sl<VpnBloc>().state.groups ?? [];
    final List<ClientGroup> groups = List.empty(growable: true);
    final index = allClientGroups.indexWhere(
      (group) => group.tag == singBox.defaultGroup,
    );
    if (index >= 0) {
      groups.add(allClientGroups[index]);
      _setGroups(groups, allClientGroups);
    }
    return GroupState(groups: groups, defaultGroup: singBox.defaultGroup);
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
    final vpnBloc = sl<VpnBloc>();
    vpnBloc.add(VpnOutboundChanged(group: groupTag, outbound: outboundTag));
    final index = state.groups.indexWhere((group) => group.tag == groupTag);
    if (index >= 0) {
      final item = state.groups[index].items?.firstWhere((item) => item.tag == outboundTag);
      if (item?.type == OutboundType.selector || item?.type == OutboundType.urltest) {
        if (state.groups.last.tag != outboundTag) {
          vpnBloc.add(
            VpnGroupExpandChanged(group: state.groups.last.tag, isExpand: false),
          );
          vpnBloc.add(VpnGroupExpandChanged(group: outboundTag, isExpand: true));
        }
      } else {
        if (state.groups.last.tag != groupTag) {
          vpnBloc.add(
            VpnGroupExpandChanged(group: state.groups.last.tag, isExpand: false),
          );
          vpnBloc.add(VpnGroupExpandChanged(group: groupTag, isExpand: true));
        }
      }
    }
  }

  void testGroup({String? groupTag}) {
    sl<VpnBloc>().add(VpnUrlTest(groupTag ?? state.defaultGroup!));
  }
}
