import 'dart:async';

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:collection/collection.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'proxies_state.dart';

/// 代理页中枢：派生组列表与节点集合（替代原 ProxiesPageViewModel）。
class ProxiesCubit extends Cubit<ProxiesState> {
  final VpnBloc _vpnBloc;
  final ProfileCubit _profileCubit;
  final SubscriptionItemCubit _subscriptionItemCubit;
  final GroupCubit _groupCubit;
  final List<StreamSubscription<dynamic>> _subs = [];

  ProxiesCubit({
    VpnBloc? vpnBloc,
    ProfileCubit? profileCubit,
    SubscriptionItemCubit? subscriptionItemCubit,
    GroupCubit? groupCubit,
  }) : _vpnBloc = vpnBloc ?? sl<VpnBloc>(),
       _profileCubit = profileCubit ?? sl<ProfileCubit>(),
       _subscriptionItemCubit =
           subscriptionItemCubit ?? sl<SubscriptionItemCubit>(),
       _groupCubit = groupCubit ?? sl<GroupCubit>(),
       super(ProxiesState.empty) {
    _subs.add(
      _vpnBloc.stream
          .map((s) => (s.proxyState, s.groups))
          .distinct()
          .listen((_) => refresh()),
    );
    _subs.add(_profileCubit.stream.listen((_) => refresh()));
    _subs.add(_subscriptionItemCubit.stream.listen((_) => refresh()));
    _subs.add(_groupCubit.stream.listen((_) => refresh()));
    refresh();
  }

  void refresh() {
    final profileId = _profileCubit.state.profileId;
    if (profileId <= 0) {
      _emitIfChanged(ProxiesState.empty);
      return;
    }
    _subscriptionItemCubit.ensureLoaded(profileId);
    final singBox = _subscriptionItemCubit.state.entryOf(profileId)?.singBox;
    if (singBox == null) {
      _emitIfChanged(ProxiesState.empty);
      return;
    }

    final allGroupItems = _buildGroupItems(singBox);

    final allGroups = <ClientGroup>[];
    for (final outboundGroup in singBox.groups) {
      // outbounds 字段只存在于 selector/urltest 判别子类上，经扩展统一收窄访问
      final itmes = outboundGroup.groupOutbounds
          // 成员里的直连出站不在 allGroupItems 里（_buildGroupItems 不收直连），
          // 找不到的成员跳过，不抛异常
          ?.map((tag) => allGroupItems.firstWhereOrNull((item) => item.tag == tag))
          .nonNulls
          .toList();
      final group = ClientGroup(
        tag: outboundGroup.tag,
        type: outboundGroup.type,
        selectable: outboundGroup.type == OutboundType.selector,
        selected: '',
        isExpand: false,
        items: itmes,
      );
      allGroups.add(group);
    }

    for (final group in _groupCubit.state.groups) {
      final targetGroup = allGroups.firstWhereOrNull((g) => g.tag == group.tag);
      if (targetGroup != null) {
        targetGroup.type = group.type;
        targetGroup.selectable = group.selectable;
        targetGroup.isExpand = group.isExpand;
        targetGroup.selected = group.selected;
        for (final item in group.items ?? []) {
          final targetItem = allGroupItems.firstWhereOrNull(
            (i) => i.tag == item.tag,
          );
          if (targetItem != null) {
            targetItem.urlTestTime = item.urlTestTime;
            targetItem.urlTestDelay = item.urlTestDelay;
          }
        }
      }
    }

    _emitIfChanged(
      ProxiesState(
        singBox: singBox,
        groups: allGroups,
        groupItems: allGroupItems.toSet(),
      ),
    );
  }

  Set<ClientGroupItem> _buildGroupItems(SingBox singBox) {
    final items = <ClientGroupItem>{};
    for (final outbound in singBox.outbounds) {
      if (outbound.type != OutboundType.direct) {
        items.add(
          ClientGroupItem(
            tag: outbound.tag,
            type: outbound.type,
            urlTestTime: 0,
            urlTestDelay: 0,
          ),
        );
      }
    }
    return items;
  }

  void setGroupExpand({required String groupTag, required bool isExpanded}) {
    if (_vpnBloc.state.proxyState is ProxyStarted) {
      _vpnBloc.add(VpnGroupExpandChanged(group: groupTag, isExpand: isExpanded));
    }
  }

  void selectProxy({required String groupTag, required String outboundTag}) {
    if (_vpnBloc.state.proxyState is ProxyStarted) {
      _vpnBloc.add(VpnOutboundChanged(group: groupTag, outbound: outboundTag));
    } else {
      SnackBarUtil.show('请先启动代理服务');
    }
  }

  void testGroup({String? groupTag}) {
    if (_vpnBloc.state.proxyState is ProxyStarted) {
      final tag = groupTag ?? state.singBox?.defaultGroup;
      if (tag?.isNotEmpty == true) {
        _groupCubit.testGroup(groupTag: tag);
      }
    } else {
      SnackBarUtil.show('请先启动代理服务');
    }
  }

  void _emitIfChanged(ProxiesState next) {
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
