import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/bloc_bridge_providers.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_proxies_vm.g.dart';

class HomeProxiesState {
  final String? defaultGroup;
  final ClientGroupItem? selectedGroupItem;
  final List<Outbound> outboundGroups;
  final List<Outbound> allOutbounds;

  HomeProxiesState({
    this.defaultGroup,
    this.selectedGroupItem,
    required this.outboundGroups,
    required this.allOutbounds,
  });

  HomeProxiesState copyWith({
    String? defaultGroup,
    ClientGroupItem? selectedGroupItem,
    List<Outbound>? outboundGroups,
    List<Outbound>? allOutbounds,
  }) {
    return HomeProxiesState(
      defaultGroup: defaultGroup ?? this.defaultGroup,
      selectedGroupItem: selectedGroupItem ?? this.selectedGroupItem,
      outboundGroups: outboundGroups ?? this.outboundGroups,
      allOutbounds: allOutbounds ?? this.allOutbounds,
    );
  }
}

@riverpod
class HomeProxiesVM extends _$HomeProxiesVM {
  @override
  HomeProxiesState build() {
    final proxyState =
        ref.watch(vpnProxyStateProvider).value ?? sl<VpnBloc>().state.proxyState;
    final profileId =
        ref.watch(selectedProfileIdProvider).value ??
        sl<ProfileCubit>().state.profileId;
    if (proxyState is! ProxyStarted || profileId <= 0) {
      return HomeProxiesState(outboundGroups: [], allOutbounds: []);
    }
    final subscriptionEntry =
        ref.watch(subscriptionItemsProvider).value?[profileId] ??
        sl<SubscriptionItemCubit>().state.entryOf(profileId);
    // 缓存未命中时触发加载（加载完成后经桥接 provider 触发重算）
    sl<SubscriptionItemCubit>().ensureLoaded(profileId);
    final singBox = subscriptionEntry?.singBox;
    if (singBox == null) {
      return HomeProxiesState(outboundGroups: [], allOutbounds: []);
    }

    final groupState =
        ref.watch(groupStateProvider).value ?? sl<GroupCubit>().state;
    ClientGroupItem? selectedGroupItem;
    final List<Outbound> outboundGroups = [];
    final List<Outbound> allOutbounds = [];
    for (var group in groupState.groups) {
      // final outboundGroup = singBox.outbounds.firstWhere(
      //   (outbound) => outbound.tag == group.tag,
      // );
      if (group.selected.isNotEmpty) {
        final selectedOutbound = singBox.outbounds.firstWhere(
          (outbound) => outbound.tag == group.selected,
        );
        // outbounds 字段只存在于 selector/urltest 判别子类上，经扩展统一收窄访问
        if (selectedOutbound.groupOutbounds?.isNotEmpty == true) {
          if (outboundGroups
              .map((element) => element.tag)
              .toList()
              .contains(selectedOutbound.tag)) {
            continue;
          }
          outboundGroups.add(selectedOutbound);
        } else {
          selectedGroupItem = group.items?.firstWhereOrNull(
            (item) => item.tag == selectedOutbound.tag,
          );
        }
      }
    }
    if (selectedGroupItem == null && outboundGroups.isEmpty) {
      return HomeProxiesState(outboundGroups: [], allOutbounds: []);
    }

    final clashModeStream = ref.watch(vpnClashModeProvider);
    return clashModeStream.when(
      data: (clashMode) {
        if (clashMode != null &&
            (clashMode.currentMode == ClashMode.rule ||
                clashMode.currentMode == ClashMode.global)) {
          allOutbounds.addAll(
            singBox.outbounds.where(
                  (outbound) =>
                      outbound.type != OutboundType.direct &&
                      outbound.tag != singBox.defaultGroup,
                ),
          );
          return HomeProxiesState(
            defaultGroup: singBox.defaultGroup,
            selectedGroupItem: selectedGroupItem,
            outboundGroups: outboundGroups,
            allOutbounds: allOutbounds,
          );
        } else {
          return HomeProxiesState(outboundGroups: [], allOutbounds: []);
        }
      },
      loading: () => HomeProxiesState(outboundGroups: [], allOutbounds: []),
      error: (e, st) => HomeProxiesState(outboundGroups: [], allOutbounds: []),
    );
  }

  String? getSelectedGroup() {
    if (state.outboundGroups.isNotEmpty) {
      return state.outboundGroups.last.tag;
    } else {
      return state.defaultGroup;
    }
  }

  String? getSelectedGroupOrOutbound() {
    if (state.outboundGroups.isNotEmpty) {
      return state.outboundGroups.last.tag;
    } else {
      return state.selectedGroupItem?.tag;
    }
  }

  void changeOutbound(String outboundTag) {
    if (state.defaultGroup != null) {
      sl<GroupCubit>().selectOutbound(state.defaultGroup!, outboundTag);
    }
  }
}
