import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/common/bloc_bridge_providers.dart';
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/subscription_item_vm.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/vm/group_vm.dart';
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
    final subscriptionItemState = ref
        .watch(subscriptionItemVMProvider(profileId))
        .value;
    if (subscriptionItemState == null) {
      return ProxiesPageState(singBox: null, groups: [], groupItems: const {});
    }

    final allGroupItems = _buildGroupItems(subscriptionItemState.singBox);

    final List<ClientGroup> allGroups = [];
    for (final outboundGroup in subscriptionItemState.singBox.groups) {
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

    final groupState = ref.watch(groupVMProvider);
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
      singBox: subscriptionItemState.singBox,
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
    if (ref.read(proxyStateStreamProvider).value == ProxyState.started) {
      ref.read(flutterSingBoxProvider).setGroupExpand(groupTag: groupTag, isExpand: isExpanded);
    }
  }

  void selectProxy({required String groupTag, required String outboundTag}) {
    if (ref.read(proxyStateStreamProvider).value == ProxyState.started) {
      ref.read(flutterSingBoxProvider).selectOutbound(groupTag: groupTag, outboundTag: outboundTag);
    } else {
      SnackBarUtil.show('请先启动代理服务');
    }
  }

  void testGroup({String? groupTag}) {
    if (ref.read(proxyStateStreamProvider).value == ProxyState.started) {
      final tag = groupTag ?? state.singBox?.defaultGroup;
      if (tag?.isNotEmpty == true) {
        ref.read(groupVMProvider.notifier).testGroup(groupTag: tag);
      }
    } else {
      SnackBarUtil.show('请先启动代理服务');
    }
  }
}
