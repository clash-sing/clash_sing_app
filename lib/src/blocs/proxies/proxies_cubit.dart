import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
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
    // 测速时内核每秒推几次分组状态，每次都走到这里：节点多时逐个线性查找会卡
    final itemsByTag = <String, ClientGroupItem>{};
    for (final item in allGroupItems) {
      itemsByTag.putIfAbsent(item.tag, () => item);
    }

    final allGroups = <ClientGroup>[];
    // 配置里每个分组的成员（含直连）：用来核对内核报的选中项是不是这一组的
    final members = <String, Set<String>>{};
    for (final outboundGroup in singBox.groups) {
      members[outboundGroup.tag] = {...?outboundGroup.groupOutbounds};
      // outbounds 字段只存在于 selector/urltest 判别子类上，经扩展统一收窄访问
      final itmes = outboundGroup.groupOutbounds
          // 成员里的直连出站不在 allGroupItems 里（_buildGroupItems 不收直连），
          // 找不到的成员跳过，不抛异常
          ?.map((tag) => itemsByTag[tag])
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

    // 内核报的分组状态（选中项、延迟）盖到配置里的分组上。
    // 要用内核报的全部分组，不能只用 GroupCubit 的：GroupCubit 只给「默认组 → 它选中的
    // 嵌套组 …」这一条链路，节点页显示的是全部分组。只盖链路上的话，别的分组的选中项
    // 永远是空的——看不到当前用的是哪个节点，点了也没有任何变化。
    //
    // 内核报的可能还是上一个订阅的分组（换订阅时先发布新 id，再合并配置、重载内核），而分组
    // 常常同名。所以每一组先核对：它的选中项和成员都得是当前配置里这一组的成员，对不上就
    // 整组当作过期的，不认（两个来源都核对）。核对看的是内容：内容恰好对得上的过期数据
    // 分不出来，会显示到内核重载完、推来新状态为止。
    bool matchesConfig(ClientGroup group) {
      final own = members[group.tag];
      if (own == null) return false;
      if (group.selected.isNotEmpty && !own.contains(group.selected)) return false;
      return (group.items ?? const <ClientGroupItem>[]).every((item) => own.contains(item.tag));
    }

    void applyDelays(ClientGroup group) {
      for (final item in group.items ?? []) {
        final targetItem = itemsByTag[item.tag];
        if (targetItem != null) {
          targetItem.urlTestTime = item.urlTestTime;
          targetItem.urlTestDelay = item.urlTestDelay;
        }
      }
    }

    final live = _vpnBloc.state.proxyState is ProxyStarted
        ? (_vpnBloc.state.groups ?? const <ClientGroup>[])
        : const <ClientGroup>[];
    // 类型和能不能选一律以当前配置为准，两个来源都不从内核取：配置才是这个订阅的定义，
    // 内核报的可能是上一个订阅的。从内核取的只有选中项、延迟，和选中链路上的展开状态。
    for (final group in live) {
      final targetGroup = allGroups.firstWhereOrNull((g) => g.tag == group.tag);
      if (targetGroup == null || !matchesConfig(group)) continue;
      targetGroup.selected = group.selected;
      applyDelays(group);
    }
    // 当前选中链路上的分组放在后面，以它为准
    for (final group in _groupCubit.state.groups) {
      final targetGroup = allGroups.firstWhereOrNull((g) => g.tag == group.tag);
      if (targetGroup == null || !matchesConfig(group)) continue;
      targetGroup.isExpand = group.isExpand;
      targetGroup.selected = group.selected;
      applyDelays(group);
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
      _hintStartFirst();
    }
  }

  /// [onFallback] 原样交给 [GroupCubit.testGroup]：真的退回内核整组测速时调用。
  void testGroup({String? groupTag, void Function()? onFallback}) {
    if (_vpnBloc.state.proxyState is ProxyStarted) {
      final tag = groupTag ?? state.singBox?.defaultGroup;
      if (tag?.isNotEmpty == true) {
        _groupCubit.testGroup(groupTag: tag, onFallback: onFallback);
      }
    } else {
      _hintStartFirst();
    }
  }

  /// 没连接时点了节点或测速。手机节点页在调用前已经把人引到电源键上、TV 节点页在没连接时
  /// 自己说明，都走不到这里；桌面会走到。这里没有 BuildContext，借提示条所在的那一层取翻译，取不到就不弹。
  void _hintStartFirst() {
    final context = SnackBarUtil.messengerContext;
    if (context == null) return;
    SnackBarUtil.show(isDesktopPlatform ? S.of(context).connectFirst : S.of(context).startProxyFirst);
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
