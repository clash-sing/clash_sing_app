
import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:flutter/material.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_group_vm.g.dart';

class HomeGroupState {
  final String? routeFinal;
  final String? groupTag;
  final String? outboundTag;

  HomeGroupState({
    this.routeFinal,
    this.groupTag,
    this.outboundTag,
  });

  HomeGroupState copyWith({
    String? routeFinal,
    String? groupTag,
    String? outboundTag,
  }) {
    return HomeGroupState(
      routeFinal: routeFinal ?? this.routeFinal,
      groupTag: groupTag ?? this.groupTag,
      outboundTag: outboundTag ?? this.outboundTag,
    );
  }
}

@riverpod
class HomeGroupVM extends _$HomeGroupVM {
  @override
  HomeGroupState build() {
    final asyncGroup = ref.watch(groupStreamProvider);
    asyncGroup.when(
      data: (group) {
        debugPrint('HomeGroupVM: data');
      },
      error: (error, stackTrace) {
        debugPrint('HomeGroupVM: $error');
      },
      loading: () {
        debugPrint('HomeGroupVM: loading');
      },
    );
    return HomeGroupState();
  }

  Future<void> refresh() async {


  }

  Future<void> setOutbound({required String groupTag, required String outboundTag}) async{
    state = state.copyWith(
      groupTag: groupTag,
      outboundTag: outboundTag,
    );
    await ref.read(flutterSingBoxProvider).selectOutbound(groupTag: groupTag, outboundTag: outboundTag);
  }

  Future<void> setGroupExpand({required String groupTag, required bool isExpand}) async {
    await ref.read(flutterSingBoxProvider).setGroupExpand(groupTag: groupTag, isExpand: isExpand);
  }
}