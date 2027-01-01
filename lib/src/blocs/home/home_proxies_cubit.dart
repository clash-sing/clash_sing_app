import 'dart:async';

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:collection/collection.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'home_proxies_state.dart';

/// 首页代理组中枢：派生当前选中链路的可选节点列表（替代原 HomeProxiesVM）。
class HomeProxiesCubit extends Cubit<HomeProxiesState> {
  final VpnBloc _vpnBloc;
  final ProfileCubit _profileCubit;
  final SubscriptionItemCubit _subscriptionItemCubit;
  final GroupCubit _groupCubit;
  final List<StreamSubscription<dynamic>> _subs = [];

  HomeProxiesCubit({
    VpnBloc? vpnBloc,
    ProfileCubit? profileCubit,
    SubscriptionItemCubit? subscriptionItemCubit,
    GroupCubit? groupCubit,
  }) : _vpnBloc = vpnBloc ?? sl<VpnBloc>(),
       _profileCubit = profileCubit ?? sl<ProfileCubit>(),
       _subscriptionItemCubit =
           subscriptionItemCubit ?? sl<SubscriptionItemCubit>(),
       _groupCubit = groupCubit ?? sl<GroupCubit>(),
       super(HomeProxiesState.empty) {
    // 仅响应 proxyState / clashMode / profileId / 订阅缓存 / 组状态变化
    _subs.add(
      _vpnBloc.stream
          .map((s) => (s.proxyState, s.clashMode))
          .distinct()
          .listen((_) => refresh()),
    );
    _subs.add(_profileCubit.stream.listen((_) => refresh()));
    _subs.add(_subscriptionItemCubit.stream.listen((_) => refresh()));
    _subs.add(_groupCubit.stream.listen((_) => refresh()));
    refresh();
  }

  void refresh() {
    final proxyState = _vpnBloc.state.proxyState;
    final profileId = _profileCubit.state.profileId;
    if (proxyState is! ProxyStarted || profileId <= 0) {
      _emitIfChanged(HomeProxiesState.empty);
      return;
    }
    _subscriptionItemCubit.ensureLoaded(profileId);
    final singBox = _subscriptionItemCubit.state.entryOf(profileId)?.singBox;
    if (singBox == null) {
      _emitIfChanged(HomeProxiesState.empty);
      return;
    }

    final groupState = _groupCubit.state;
    ClientGroupItem? selectedGroupItem;
    final outboundGroups = <Outbound>[];
    final allOutbounds = <Outbound>[];
    for (final group in groupState.groups) {
      if (group.selected.isNotEmpty) {
        final selectedOutbound = singBox.outbounds.firstWhere(
          (outbound) => outbound.tag == group.selected,
        );
        // outbounds 字段只存在于 selector/urltest 判别子类上，经扩展统一收窄访问
        if (selectedOutbound.groupOutbounds?.isNotEmpty == true) {
          if (outboundGroups.map((e) => e.tag).contains(selectedOutbound.tag)) {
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
      _emitIfChanged(HomeProxiesState.empty);
      return;
    }

    final clashMode = _vpnBloc.state.clashMode;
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
      // 只列默认组的成员：内核不接受在一个组里选它没有收的分组或节点
      final byTag = {for (final outbound in allOutbounds) outbound.tag: outbound};
      final members = singBox.outbounds
          .firstWhereOrNull((outbound) => outbound.tag == singBox.defaultGroup)
          ?.groupOutbounds;
      _emitIfChanged(
        HomeProxiesState(
          defaultGroup: singBox.defaultGroup,
          selectedGroupItem: selectedGroupItem,
          outboundGroups: outboundGroups,
          allOutbounds: allOutbounds,
          groupMembers: [for (final tag in members ?? const <String>[]) ?byTag[tag]],
        ),
      );
    } else {
      _emitIfChanged(HomeProxiesState.empty);
    }
  }

  String? getSelectedGroup() {
    if (state.outboundGroups.isNotEmpty) {
      return state.outboundGroups.last.tag;
    }
    return state.defaultGroup;
  }

  /// 默认组里选中的成员。选中的是分组时就是这个分组，不管它里面又选中了哪个分组。
  String? getSelectedMember() => state.outboundGroups.firstOrNull?.tag ?? state.selectedGroupItem?.tag;

  void changeOutbound(String outboundTag) {
    final defaultGroup = state.defaultGroup;
    if (defaultGroup != null) {
      _groupCubit.selectOutbound(defaultGroup, outboundTag);
    }
  }

  void _emitIfChanged(HomeProxiesState next) {
    if (next == state) return;
    emit(next);
  }

  @override
  Future<void> close() async {
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    return super.close();
  }
}
