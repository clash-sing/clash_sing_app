import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/common/bloc_bridge_providers.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:collection/collection.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'proxies_page_vm.g.dart';

class ProxiesPageState {
  ProxiesPageState({this.singBox, this.groups = const [], this.groupItems = const {}});
  final SingBox? singBox;
  final List<ClientGroup> groups;
  final Set<ClientGroupItem> groupItems;

  ProxiesPageState copyWith({
    SingBox? singBox,
    List<ClientGroup>? groups,
    Set<ClientGroupItem>? groupItems,
  }) {
    return ProxiesPageState(
      singBox: singBox ?? this.singBox,
      groups: groups ?? this.groups,
      groupItems: groupItems ?? this.groupItems,
    );
  }
}

@riverpod
class ProxiesPageViewModel extends _$ProxiesPageViewModel {
  @override
  ProxiesPageState build() {
    final profileId =
        ref.watch(selectedProfileIdProvider).value ??
        sl<ProfileCubit>().state.profileId;
    if (profileId <= 0) {
      return ProxiesPageState(singBox: null, groups: [], groupItems: const {});
    }
    final subscriptionEntry =
        ref.watch(subscriptionItemsProvider).value?[profileId] ??
        sl<SubscriptionItemCubit>().state.entryOf(profileId);
    // 缓存未命中时触发加载（加载完成后经桥接 provider 触发重算）
    sl<SubscriptionItemCubit>().ensureLoaded(profileId);
    final singBox = subscriptionEntry?.singBox;
    if (singBox == null) {
      return ProxiesPageState(singBox: null, groups: [], groupItems: const {});
    }

    final allGroupItems = _buildGroupItems(singBox);

    final List<ClientGroup> allGroups = [];
    for (final outboundGroup in singBox.groups) {
      // outbounds 字段只存在于 selector/urltest 判别子类上，经扩展统一收窄访问
      final itmes = outboundGroup.groupOutbounds
          ?.map((tag) => allGroupItems.firstWhere((item) => item.tag == tag))
          .toList();
      ClientGroup group = ClientGroup(
        tag: outboundGroup.tag,
        type: outboundGroup.type,
        selectable: outboundGroup.type == OutboundType.selector,
        selected: '',
        isExpand: false,
        items: itmes,
      );
      allGroups.add(group);
    }

    final groupState =
        ref.watch(groupStateProvider).value ?? sl<GroupCubit>().state;
    for (final group in groupState.groups) {
      final targetGroup = allGroups.firstWhereOrNull((g) => g.tag == group.tag);
      if (targetGroup != null) {
        targetGroup.type = group.type;
        targetGroup.selectable = group.selectable;
        targetGroup.isExpand = group.isExpand;
        targetGroup.selected = group.selected;
        for (final item in group.items ?? []) {
          final targetItem = allGroupItems.firstWhereOrNull((i) => i.tag == item.tag);
          if (targetItem != null) {
            targetItem.urlTestTime = item.urlTestTime;
            targetItem.urlTestDelay = item.urlTestDelay;
          }
        }
      }
    }

    return ProxiesPageState(
      singBox: singBox,
      groups: allGroups,
      groupItems: allGroupItems.toSet(),
    );
  }

  Set<ClientGroupItem> _buildGroupItems(SingBox singBox) {
    Set<ClientGroupItem> items = {};
    for (final outbound in singBox.outbounds) {
      if (outbound.type != OutboundType.direct) {
        items.add(
          ClientGroupItem(tag: outbound.tag, type: outbound.type, urlTestTime: 0, urlTestDelay: 0),
        );
      }
    }
    return items;
  }

  void setGroupExpand({required String groupTag, required bool isExpanded}) {
    final vpnBloc = sl<VpnBloc>();
    if (vpnBloc.state.proxyState is ProxyStarted) {
      vpnBloc.add(VpnGroupExpandChanged(group: groupTag, isExpand: isExpanded));
    }
  }

  void selectProxy({required String groupTag, required String outboundTag}) {
    final vpnBloc = sl<VpnBloc>();
    if (vpnBloc.state.proxyState is ProxyStarted) {
      vpnBloc.add(VpnOutboundChanged(group: groupTag, outbound: outboundTag));
    } else {
      SnackBarUtil.show('请先启动代理服务');
    }
  }

  void testGroup({String? groupTag}) {
    if (sl<VpnBloc>().state.proxyState is ProxyStarted) {
      final tag = groupTag ?? state.singBox?.defaultGroup;
      if (tag?.isNotEmpty == true) {
        sl<GroupCubit>().testGroup(groupTag: tag);
      }
    } else {
      SnackBarUtil.show('请先启动代理服务');
    }
  }
}
