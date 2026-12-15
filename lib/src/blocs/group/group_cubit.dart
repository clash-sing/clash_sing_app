import 'dart:async';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/utils/node_delay_test.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

part 'group_state.dart';

/// 代理组中枢：订阅 VpnBloc / ProfileCubit / SubscriptionItemCubit，
/// 派生出当前选中链路的组列表（替代原 GroupVM）。
class GroupCubit extends Cubit<GroupState> {
  final VpnBloc _vpnBloc;
  final ProfileCubit _profileCubit;
  final SubscriptionItemCubit _subscriptionItemCubit;
  /// 测速用的接口；为空时用本机 Clash API（[_clashApiProbe]）。测试里换掉。
  final NodeDelayProbe Function()? _probeOverride;
  final LatencyVerdicts _verdicts;
  final List<StreamSubscription<dynamic>> _subs = [];

  GroupCubit({
    VpnBloc? vpnBloc,
    ProfileCubit? profileCubit,
    SubscriptionItemCubit? subscriptionItemCubit,
    NodeDelayProbe Function()? delayProbe,
    LatencyVerdicts? verdicts,
  }) : _vpnBloc = vpnBloc ?? sl<VpnBloc>(),
       _probeOverride = delayProbe,
       _verdicts = verdicts ?? latencyVerdicts,
       _profileCubit = profileCubit ?? sl<ProfileCubit>(),
       _subscriptionItemCubit =
           subscriptionItemCubit ?? sl<SubscriptionItemCubit>(),
       super(const GroupState()) {
    // 仅响应 proxyState / groups 变化；clientStatus 高频更新不触发重算
    _subs.add(
      _vpnBloc.stream
          .map((s) => (s.proxyState, s.groups))
          .distinct()
          .listen((_) => refresh()),
    );
    _subs.add(_profileCubit.stream.listen((_) => refresh()));
    _subs.add(_subscriptionItemCubit.stream.listen((_) => refresh()));
    refresh();
  }

  /// 重新计算派生状态（输入任一变化时调用）。
  void refresh() {
    final proxyState = _vpnBloc.state.proxyState;
    final profileId = _profileCubit.state.profileId;
    if (proxyState is! ProxyStarted || profileId <= 0) {
      _emitIfChanged(const GroupState());
      return;
    }
    // 缓存未命中时触发加载（加载完成后经 stream 回调再次 refresh）
    _subscriptionItemCubit.ensureLoaded(profileId);
    final singBox = _subscriptionItemCubit.state.entryOf(profileId)?.singBox;
    if (singBox == null) {
      _emitIfChanged(const GroupState());
      return;
    }
    final allClientGroups = _vpnBloc.state.groups ?? const <ClientGroup>[];
    final groups = <ClientGroup>[];
    final index = allClientGroups.indexWhere(
      (group) => group.tag == singBox.defaultGroup,
    );
    if (index >= 0) {
      groups.add(allClientGroups[index]);
      _setGroups(groups, allClientGroups);
    }
    _emitIfChanged(
      GroupState(groups: groups, defaultGroup: singBox.defaultGroup),
    );
  }

  void _setGroups(List<ClientGroup> groups, List<ClientGroup> allGroups) {
    final selectedTag = groups.last.selected;
    final index =
        groups.last.items?.indexWhere((item) => item.tag == selectedTag) ?? -1;
    if (index >= 0) {
      final selectedItem = groups.last.items?[index];
      if (selectedItem?.type == OutboundType.selector ||
          selectedItem?.type == OutboundType.urltest) {
        final selectedGroup = allGroups.firstWhere(
          (group) => group.tag == selectedItem!.tag,
        );
        groups.add(selectedGroup);
        _setGroups(groups, allGroups);
      }
    }
  }

  void selectOutbound(String groupTag, String outboundTag) {
    _vpnBloc.add(VpnOutboundChanged(group: groupTag, outbound: outboundTag));
    final index = state.groups.indexWhere((group) => group.tag == groupTag);
    if (index >= 0) {
      final item = state.groups[index].items?.firstWhere(
        (item) => item.tag == outboundTag,
      );
      if (item?.type == OutboundType.selector ||
          item?.type == OutboundType.urltest) {
        if (state.groups.last.tag != outboundTag) {
          _vpnBloc.add(
            VpnGroupExpandChanged(group: state.groups.last.tag, isExpand: false),
          );
          _vpnBloc.add(
            VpnGroupExpandChanged(group: outboundTag, isExpand: true),
          );
        }
      } else {
        if (state.groups.last.tag != groupTag) {
          _vpnBloc.add(
            VpnGroupExpandChanged(group: state.groups.last.tag, isExpand: false),
          );
          _vpnBloc.add(VpnGroupExpandChanged(group: groupTag, isExpand: true));
        }
      }
    }
  }

  /// 对 [groupTag] 这一组测速：逐个节点测（见 `node_delay_test.dart`），测不通的马上记为
  /// 超时；逐个测速测不成时退回内核的整组测速。
  void testGroup({String? groupTag}) {
    final tag = groupTag ?? state.defaultGroup;
    if (tag == null) return;
    unawaited(_testNodes(tag));
  }

  Future<void> _testNodes(String tag) async {
    final nodes = leafNodes(tag, _vpnBloc.state.groups ?? const <ClientGroup>[]);
    if (nodes.isEmpty) {
      _vpnBloc.add(VpnUrlTest(tag));
      return;
    }
    _verdicts.clearNodes(nodes);
    final tested = await testNodes(
      nodes,
      (_probeOverride ?? _clashApiProbe)(),
      onResult: (node, result) {
        if (result is NodeDelayFailed) _verdicts.markNodeFailed(node);
      },
    );
    if (!tested) _vpnBloc.add(VpnUrlTest(tag));
  }

  /// 本机 Clash API 的测速接口；测试地址和配置里自动选择组用的一样（订阅 → 全局 → 默认）。
  NodeDelayProbe _clashApiProbe() {
    final profile = _subscriptionItemCubit.state.entryOf(_profileCubit.state.profileId)?.profile;
    return clashApiDelayProbe(
      port: CsSettingsStorage().effectiveClashApiPort ?? CsSettingsStorage().getClashApiPort(),
      url: profile == null ? '' : resolveTestUrl(profile),
    );
  }

  void _emitIfChanged(GroupState next) {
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
