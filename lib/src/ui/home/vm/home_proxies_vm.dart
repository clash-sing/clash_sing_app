import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/vm/group_vm.dart';
import 'package:clash_sing_app/src/vm/profile_detail_vm.dart';
import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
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
    final profileDetailState = ref.watch(profileDetailVMProvider);
    if (profileDetailState.profile == null) {
      return HomeProxiesState(
        outboundGroups: [],
        allOutbounds: [],
      );
    }
    final groupState = ref.watch(groupVMProvider);
    ClientGroupItem? selectedGroupItem;
    final List<Outbound> outboundGroups = [];
    final List<Outbound> allOutbounds = [];
    for (var group in groupState.groups) {
      final outboundGroup = profileDetailState.singBox?.outbounds.firstWhere(
        (outbound) => outbound.tag == group.tag,
      );
      if (outboundGroup != null) {
        if (group.selected.isNotEmpty) {
          final selectedOutbound = profileDetailState.singBox?.outbounds.firstWhere(
            (outbound) => outbound.tag == group.selected,
          );
          if (selectedOutbound != null) {
            debugPrint('HomeProxiesVM >> Adding outbound group: ${selectedOutbound.tag}');
            if (selectedOutbound.outbounds?.isNotEmpty == true) {
              if (outboundGroups
                  .map((element) => element.tag)
                  .toList()
                  .contains(selectedOutbound.tag)) {
                continue;
              }
              outboundGroups.add(selectedOutbound);
            } else {
              selectedGroupItem = group.items?.firstWhereOrNull( (item) => item.tag == selectedOutbound.tag);
            }
          }
        }
      }
    }
    if (selectedGroupItem == null && outboundGroups.isEmpty) {
      return HomeProxiesState(
        outboundGroups: [],
        allOutbounds: [],
      );
    }

    final clashModeStream = ref.watch(clashModeStreamProvider);
    return clashModeStream.when(
      data: (clashMode) {
        if (clashMode.currentMode == ClashMode.rule) {
          allOutbounds.addAll(
            profileDetailState.singBox?.outbounds.where(
                  (outbound) =>
                      outbound.type != OutboundType.direct &&
                      outbound.tag != profileDetailState.defaultGroup,
                ) ??
                [],
          );
          return HomeProxiesState(
            defaultGroup: profileDetailState.defaultGroup,
            selectedGroupItem: selectedGroupItem,
            outboundGroups: outboundGroups,
            allOutbounds: allOutbounds,
          );
        } else if (clashMode.currentMode == ClashMode.global) {
          allOutbounds.addAll(
            profileDetailState.singBox?.outbounds.where(
                  (outbound) =>
                      outbound.type != OutboundType.direct &&
                      outbound.outbounds?.isNotEmpty == false,
                ) ??
                [],
          );
          return HomeProxiesState(
            defaultGroup: profileDetailState.defaultGroup,
            selectedGroupItem: selectedGroupItem,
            outboundGroups: outboundGroups,
            allOutbounds: allOutbounds,
          );
        } else {
          return HomeProxiesState(
            outboundGroups: [],
            allOutbounds: [],
          );
        }
      },
      loading: () => HomeProxiesState(
        outboundGroups: [],
        allOutbounds: [],
      ),
      error: (e, st) => HomeProxiesState(
        outboundGroups: [],
        allOutbounds: [],
      ),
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
      ref.read(groupVMProvider.notifier).selectOutbound(state.defaultGroup!, outboundTag);
    }
  }
}
