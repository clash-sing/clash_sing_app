import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/vm/group_vm.dart';
import 'package:clash_sing_app/src/vm/profile_detail_vm.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_symbols_icons/material_symbols_metadata.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'proxies_page_vm.g.dart';

class ProxiesPageState {
  ProxiesPageState({this.singBox, this.groups = const [], this.groupItems = const []});
  final SingBox? singBox;
  final List<ClientGroup> groups;
  final List<ClientGroupItem> groupItems;

  ProxiesPageState copyWith({
    SingBox? singBox,
    List<ClientGroup>? groups,
    List<ClientGroupItem>? groupItems,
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
    final profileDetail = ref.watch(profileDetailVMProvider);
    if (profileDetail.singBox == null) {
      return ProxiesPageState(singBox: null, groups: [], groupItems: []);
    }
    // ref.listen(profileDetailVMProvider.select((state) => state.singBox), (previous, next) {
    //   debugPrint('ProxiesPageViewModel: singBox changed');
    //   state = state.copyWith(singBox: next);
    // });
    final allGroupItems = _buildGroupItems(profileDetail.singBox!);
    // final stateGroupItems = state.groupItems;
    // for (final groupItem in stateGroupItems) {
    //   final srcGroupItem = allGroupItems.firstWhereOrNull(
    //     (item) => item.tag == groupItem.tag && item.type == groupItem.type,
    //   );
    //   if (srcGroupItem == null) {
    //     stateGroupItems.remove(groupItem);
    //   }
    // }
    // for (final groupItem in allGroupItems) {
    //   final srcGroupItem = stateGroupItems.firstWhereOrNull(
    //     (item) => item.tag == groupItem.tag && item.type == groupItem.type,
    //   );
    //   if (srcGroupItem == null) {
    //     stateGroupItems.insert(0, groupItem);
    //   }
    // }

    final List<ClientGroup> allGroups = [];
    for (final outboundGroup in profileDetail.singBox!.groups) {
      final itmes = outboundGroup.outbounds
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

    return ProxiesPageState(
      singBox: profileDetail.singBox,
      groups: allGroups,
      groupItems: allGroupItems,
    );

    // final profileDetail = ref.watch(profileDetailVMProvider);
    // final singBox = profileDetail.singBox;

    // if (singBox != null) {
    //   singBox.outbounds.map((outbound) {
    //     return ClientGroupItem(
    //       tag: outbound.tag,
    //       type: outbound.type,
    //       urlTestTime: null,
    //       urlTestDelay: null,
    //     );
    //   });

    //   debugPrint('singBox: ${singBox.toJson()}');
    //   for (Outbound groupOutnound in singBox.outbounds.where(
    //     (outbound) => outbound.outbounds?.isNotEmpty == true,
    //   )) {
    //     groupOutnound.outbounds?.map((tag) {
    //       return ClientGroupItem(tag: outbound.tag, name: outbound.name, type: outbound.type);
    //     }).toList();
    //   }
    //   // ref.listen(groupVMProvider, (previous, next) {
    //   //   debugPrint('groupVMProvider changed: ${next.groups.length} groups');
    //   // });
    // }
    // final groupState = ref.watch(groupVMProvider);
    // if (groupState.groups.isNotEmpty) {
    //   debugPrint('groupVMProvider groups: ${groupState.groups.length} groups');
    // }

    // return ProxiesPageState(singBox: null, groups: []);
  }

  List<ClientGroupItem> _buildGroupItems(SingBox singBox) {
    List<ClientGroupItem> items = [];
    for (final outbound in singBox.outbounds) {
      if (outbound.type != OutboundType.direct) {
        items.add(
          ClientGroupItem(tag: outbound.tag, type: outbound.type, urlTestTime: 0, urlTestDelay: 0),
        );
      }
    }
    return items;
  }
}
