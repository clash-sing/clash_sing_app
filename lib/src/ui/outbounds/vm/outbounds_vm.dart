import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/vm/profile_detail_vm.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'outbounds_vm.g.dart';

class OutboundsState {
  final List<Outbound> groups;
  final List<Outbound> allOutbounds;
  final List<ClientGroup> clientGroups;
  final String? defaultGroup;

  OutboundsState({
    this.groups = const [],
    this.allOutbounds = const [],
    this.clientGroups = const [],
    this.defaultGroup,
  });

  OutboundsState copyWith({
    required List<Outbound> groups,
    required List<Outbound> allOutbounds,
    required List<ClientGroup> clientGroups,
    String? defaultGroup,
  }) {
    return OutboundsState(
      groups: groups,
      allOutbounds: allOutbounds,
      clientGroups: clientGroups,
      defaultGroup: defaultGroup,
    );
  }
}

@riverpod
class OutboundsVm extends _$OutboundsVm {
  @override
  OutboundsState build() {
    final profileDetail = ref.watch(profileDetailVMProvider);
    List<Outbound> groups =
        profileDetail.singBox?.outbounds
            .where(
              (outbound) =>
                  (outbound.type == OutboundType.selector || outbound.type == OutboundType.urltest),
            )
            .toList(growable: false) ??
        [];
    final List<ClientGroup> clientGroups = ref.watch(groupStreamProvider).value ?? [];
    return OutboundsState(
      groups: groups,
      allOutbounds: profileDetail.singBox?.outbounds ?? [],
      clientGroups: clientGroups,
    );
  }
}


