import 'dart:async';

import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/injection.dart';
import 'package:clash_sing_app/src/storage/settings_resolver.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/utils/node_delay_test.dart';
import 'package:clash_sing_app/src/utils/sing_box_ext.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, listEquals;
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

  /// 还没测完的整组测速各自怎么收尾（见 [_holdDuringGroupTest]）：cubit 关掉时都收掉。
  final Set<void Function()> _endHolds = {};

  /// 已经处理过「连上后自己测一次」的那次连接（见 [_testAfterConnect]）。
  int? _autoTested;

  /// 离开上一次连接时留下的分组。内核重启可以不经过「已停止」，这时它会留到新的连接里，
  /// 里面的测速结果是上一次的。macOS 上连着时换订阅，也把手上的分组记在这里。
  List<ClientGroup>? _previousGroups;

  /// 内核正在用哪个订阅的配置。连着时换订阅，要等内核离开这次连接才换成新的：
  /// 在那之前读到的分组还是上一个订阅的。macOS 上不离开连接，马上换成新的，靠 [_previousGroups] 分辨。
  int? _connectedProfile;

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
            if (s.$1 is! ProxyStarted) {
              _connection++;
              _previousGroups = s.$2;
              _connectedProfile = _profileCubit.state.profileId;
            }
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
    if (proxyState is! ProxyStarted) _connectedProfile = profileId;
    _connectedProfile ??= profileId;
    // macOS 上换订阅时内核直接换配置，不离开这次连接：手上的分组还是上一个订阅的，等新的到了再记
    if (_connectedProfile != profileId && defaultTargetPlatform == TargetPlatform.macOS) {
      _previousGroups = _vpnBloc.state.groups;
      _connectedProfile = profileId;
    }
    // 存着的配置内核起不来，或读不到配置文件：更新是唯一的出路，不能因为选着的节点有错就不更新。
    // 各个订阅的记录留着：换了订阅以后这个报错还在，清记录会清到新订阅的，它就回到默认成员了
    if (proxyState case ProxyStopped(:final errMessage?)
        when profileId > 0 &&
            (VpnErrorText.hintOf(errMessage) == VpnErrorHint.badConfig ||
                VpnErrorText.kindOf(errMessage) == VpnErrorKind.configMissing)) {
      SettingsStorage().releaseSelectedOutbounds();
    }
    if (proxyState is! ProxyStarted || profileId <= 0) {
      _emitIfChanged(const GroupState());
      return;
    }
    // 缓存未命中时触发加载（加载完成后经 stream 回调再次 refresh）
    _subscriptionItemCubit.ensureLoaded(profileId);
    final allClientGroups = _vpnBloc.state.groups ?? const <ClientGroup>[];
    if (allClientGroups.isNotEmpty &&
        !identical(allClientGroups, _previousGroups) &&
        _connectedProfile == profileId) {
      SettingsStorage().rememberSelectedOutbounds(profileId, {
        for (final group in allClientGroups)
          if (group.type == OutboundType.selector && group.selected.isNotEmpty) group.tag: group.selected,
      });
    }
    final singBox = _subscriptionItemCubit.state.entryOf(profileId)?.singBox;
    if (singBox == null) {
      _emitIfChanged(const GroupState());
      return;
    }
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
    _testAfterConnect(groups);
  }

  /// 连上后第一次在 [chain]（当前选中的链路）上看到自动选择组时，正在用的节点还没有测速结果的，
  /// 逐个测这一组的节点，每次连接最多一次。只看正在用的那个：别的自动选择组可能有相同的节点，
  /// 先测完了，它的结果不会让这一组换节点。
  ///
  /// 内核连上后自己会测一轮，但整批测完才写结果（sing-box 1.14.5 起），在那之前自动选择组
  /// 一直用组里第一个节点；第一个不通或很慢时，要等好几秒才换。单个节点的测速接口每测完一个
  /// 就让自动选择组重选，有一个测通就能用上。余下的比较仍由内核那一轮完成。
  /// 测试地址不是 `https://` 开头时这个接口测不了（见 [clashApiDelayProbe]），只能等内核那一轮。
  ///
  /// 等分组的这段时间里用户已经点了测速的，不启动：用户那一轮正在逐个测，再发起一轮会让它作废。
  /// 在途的请求按这一组的全部成员找，用户点的测速不只测 [_autoTestNodes]。
  void _testAfterConnect(List<ClientGroup> chain) {
    final all = _vpnBloc.state.groups;
    if (chain.isEmpty || all == null || identical(all, _previousGroups) || _autoTested == _connection) return;
    final index = chain.indexWhere((group) => group.type == OutboundType.urltest);
    if (index < 0) return;
    _autoTested = _connection;
    final tag = chain[index].tag;
    if (_recordTimeOf(chain.last.selected) != 0) return;
    final profileId = _profileCubit.state.profileId;
    if (leafNodes(tag, all).any((node) => _inFlight.containsKey((_connection, profileId, node)))) return;
    unawaited(_testNodes(tag, null, untilFirstOk: true));
  }

  /// 自动选择组 [tag] 真正可能用上的节点：成员是手动选择组的，只取它选中的成员（内核比较时用的
  /// 就是选中的那个，没选中的测通了也用不上），找不到选中的成员时这个组不算。其余同 [leafNodes]。
  ///
  /// 直连不测：它不经过节点，多半最先测通，内核会马上选中它，流量就改走直连。要不要用直连，
  /// 留给内核整批测完以后比较。
  List<String> _autoTestNodes(String tag, List<ClientGroup> groups) => leafNodes(tag, [
    for (final group in groups)
      ClientGroup(
        tag: group.tag,
        type: group.type,
        selectable: group.selectable,
        selected: group.selected,
        isExpand: group.isExpand,
        items: [
          for (final item in group.items ?? const <ClientGroupItem>[])
            if (item.type != OutboundType.direct &&
                (group.type != OutboundType.selector || item.tag == group.selected))
              item,
        ],
      ),
  ]);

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

  /// [untilFirstOk]：连上后自己测的那一轮（见 [_testAfterConnect]）。有一个节点测通就不再发起
  /// 新的；用户没有点测速，所以不写、也不撤结论；测不成时不退回整组测速，内核自己正在测。
  /// 只测可能用上的节点（[_autoTestNodes]）；用户点的测速测全部成员。
  Future<void> _testNodes(String tag, void Function()? onFallback, {bool untilFirstOk = false}) async {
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

    final groups = _vpnBloc.state.groups ?? const <ClientGroup>[];
    final nodes = untilFirstOk ? _autoTestNodes(tag, groups) : leafNodes(tag, groups);
    if (nodes.isEmpty) {
      if (untilFirstOk) return;
      onFallback?.call();
      _vpnBloc.add(VpnUrlTest(tag));
      return;
    }
    if (!untilFirstOk) _verdicts.clearNodes(nodes);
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

    if (untilFirstOk) {
      var passed = false;
      // 后面的不用测了：正在用的节点有了结果（内核自己测出来的，或者界面进程冻结期间测通的）；
      // 用户改选了别的节点，这一组不再使用；成员里的手动选择组换了选中的节点，要测的节点变了
      bool needed() =>
          state.groups.any((group) => group.tag == tag) &&
          _recordTimeOf(state.groups.last.selected) == 0 &&
          listEquals(_autoTestNodes(tag, _vpnBloc.state.groups ?? const <ClientGroup>[]), nodes);
      _verdicts.beginRound();
      try {
        await testNodes(
          nodes,
          (node) => current() && needed() && !passed ? probeOnce(node) : Future.value(const NodeDelayUnknown()),
          onResult: (_, result) => passed = passed || result is NodeDelayOk,
        );
      } finally {
        _verdicts.endRound();
      }
      return;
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
      _holdDuringGroupTest(nodes, current);
      _vpnBloc.add(VpnUrlTest(tag));
    }
  }

  /// 整组测速的结果也是一个一个回来的：[nodes] 的记录都变过（测通的换成新的，测不通的被内核撤掉）
  /// 之前算在测，节点列表不在用户手底下重排。原来没有记录、又测不通的节点看不出变化，所以
  /// 一段时间没有新结果也算测完。
  void _holdDuringGroupTest(List<String> nodes, bool Function() current) {
    Map<String, int> records() => {
      for (final group in _vpnBloc.state.groups ?? const <ClientGroup>[])
        for (final item in group.items ?? const <ClientGroupItem>[]) item.tag: item.urlTestTime,
    };
    final before = records();
    final waiting = nodes.toSet();
    Timer? quiet;
    late final StreamSubscription<dynamic> sub;
    void end() {
      _endHolds.remove(end);
      quiet?.cancel();
      unawaited(sub.cancel());
      _verdicts.endRound();
    }

    void restart() {
      quiet?.cancel();
      quiet = Timer(LatencyVerdicts.settleFor(1), end);
    }

    _verdicts.beginRound();
    sub = _vpnBloc.stream.map((s) => (s.proxyState, s.groups)).distinct().listen((_) {
      if (!current()) return end();
      final now = records();
      final left = waiting.length;
      waiting.removeWhere((node) => now[node] != before[node]);
      if (waiting.isEmpty) return end();
      if (waiting.length < left) restart();
    });
    _endHolds.add(end);
    restart();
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
  /// 不是完整的 `https://` 地址时测不成（见 [clashApiDelayProbe]）。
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
    for (final end in [..._endHolds]) {
      end();
    }
    for (final sub in _subs) {
      await sub.cancel();
    }
    _subs.clear();
    return super.close();
  }
}
