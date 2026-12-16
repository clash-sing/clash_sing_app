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

  /// 每个分组最近一次测速的轮次号：对同一分组发起新一轮时加一，上一轮随之作废。
  /// 按分组记：对另一个分组测速不影响这一组正在跑的那一轮。
  final Map<String, int> _rounds = {};

  /// 连接代次：内核每离开一次 ProxyStarted 加一。上一条连接上发起的测速随之作废，
  /// 断开后很快又连上（中间的状态没被别处看到）也一样。
  int _connection = 0;

  /// 还没回来的测速请求。同一个节点同时只测一次，后发起的一轮共用它的结果：同时测两次的话，
  /// 后回来的失败会让内核删掉先回来的延迟。连接和订阅也在键里，上一条连接上的请求不共用。
  ///
  /// recordTime 是发起请求时内核里这个节点的记录时间。之后才出现的新记录说明这期间测通了：
  /// 界面进程被系统冻结时内核照常测完，恢复后本机这一侧的等待已经过期，不能当成测不通。
  final Map<(int connection, int profileId, String node), ({int recordTime, Future<NodeDelay> result})> _inFlight = {};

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
          .listen((s) {
            if (s.$1 is! ProxyStarted) _connection++;
            refresh();
          }),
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
  ///
  /// [onFallback] 在真的发出整组测速之前调用（分组里找不到节点时同步调用）：整组测速的
  /// 估算时间从这一刻起算。逐个测速全部测成、或这一轮已经作废时不调用。
  void testGroup({String? groupTag, void Function()? onFallback}) {
    final tag = groupTag ?? state.defaultGroup;
    if (tag == null) return;
    unawaited(_testNodes(tag, onFallback));
  }

  Future<void> _testNodes(String tag, void Function()? onFallback) async {
    // 这一轮的身份。结论属于「这一次连接 + 这个订阅」（见 LatencyVerdicts.useScope）：
    // 同一分组又测了一次、连接断开或重连、换了订阅、cubit 关了，这一轮就作废——不再发
    // 新请求，回来的结果不写，也不退回整组测速（内核可能已经停了或正在重启）。同一分组
    // 又测了一次时，在途的请求由新的一轮共用（见 _inFlight）。
    final round = (_rounds[tag] ?? 0) + 1;
    _rounds[tag] = round;
    final connection = _connection;
    final profileId = _profileCubit.state.profileId;
    bool current() =>
        !isClosed &&
        _vpnBloc.state.proxyState is ProxyStarted &&
        _connection == connection &&
        _profileCubit.state.profileId == profileId &&
        _rounds[tag] == round;

    final nodes = leafNodes(tag, _vpnBloc.state.groups ?? const <ClientGroup>[]);
    if (nodes.isEmpty) {
      onFallback?.call();
      _vpnBloc.add(VpnUrlTest(tag));
      return;
    }
    _verdicts.clearNodes(nodes);
    final probe = (_probeOverride ?? _clashApiProbe)();
    final recordTimes = <String, int>{};
    Future<NodeDelay> probeOnce(String node) {
      final key = (connection, profileId, node);
      final request = _inFlight[key] ??= (
        recordTime: _recordTimeOf(node),
        result: probe(node).whenComplete(() => _inFlight.remove(key)),
      );
      recordTimes[node] = request.recordTime;
      return request.result;
    }

    final bool tested;
    _verdicts.beginRound();
    try {
      tested = await testNodes(
        nodes,
        // 作废以后按「没测成」结束：testNodes 不再领新节点
        (node) => current() ? probeOnce(node) : Future.value(const NodeDelayUnknown()),
        onResult: (node, result) {
          if (result is NodeDelayFailed && current()) {
            _verdicts.markNodeFailed(node, recordTime: recordTimes[node] ?? 0);
          }
        },
      );
    } finally {
      _verdicts.endRound();
    }
    if (!tested && current()) {
      onFallback?.call();
      _vpnBloc.add(VpnUrlTest(tag));
    }
  }

  /// 内核现在给 [node] 的测速记录的时间；没有记录、分组里找不到这个节点时为 0。
  int _recordTimeOf(String node) {
    for (final group in _vpnBloc.state.groups ?? const <ClientGroup>[]) {
      for (final item in group.items ?? const <ClientGroupItem>[]) {
        if (item.tag == node) return item.urlTestTime;
      }
    }
    return 0;
  }

  /// 本机 Clash API 的测速接口；测试地址和配置里自动选择组用的一样（订阅 → 全局 → 默认）；
  /// 不是完整的 `https://` 地址时测不成，退回整组测速（见 [clashApiDelayProbe]）。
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
