import 'dart:async';

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/utils/node_delay_test.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 一轮测速的结果只写进发起它的那一轮：同一分组又测了一次、连接断开或重连、换了订阅、
/// cubit 关了以后，还在路上的请求回来也不再写结论、不再发新请求、不再退回整组测速。

class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc() : super(singBox: NoopFlutterSingBox());

  final _controller = StreamController<VpnState>.broadcast();
  VpnState _state = const VpnState();
  final List<VpnEvent> events = [];

  @override
  VpnState get state => _state;

  @override
  Stream<VpnState> get stream => _controller.stream;

  @override
  void add(VpnEvent event) => events.add(event);

  void push(VpnState next) {
    _state = next;
    _controller.add(next);
  }
}

class _FakeProfileCubit extends ProfileCubit {
  _FakeProfileCubit() : super(vpnBloc: _FakeVpnBloc(), initialProfileId: 0);

  ProfileState current = const ProfileState(profileId: 1);

  @override
  ProfileState get state => current;
}

class _FakeSubscriptionItemCubit extends SubscriptionItemCubit {
  _FakeSubscriptionItemCubit();

  @override
  SubscriptionItemsState get state => const SubscriptionItemsState();

  @override
  Future<void> ensureLoaded(int profileId) async {}
}

ClientGroupItem _item(String tag) => ClientGroupItem(tag: tag, type: 'shadowsocks', urlTestTime: 0, urlTestDelay: 0);

ClientGroup _group(String tag, List<String> nodes) => ClientGroup(
  tag: tag,
  type: 'selector',
  selectable: true,
  selected: nodes.first,
  isExpand: false,
  items: [for (final n in nodes) _item(n)],
);

/// 每个请求挂着，测试决定它什么时候、以什么结果回来。
class _Rig {
  _Rig(List<ClientGroup> groups) {
    vpn.push(VpnState(proxyState: const ProxyStarted(), groups: groups));
    cubit = GroupCubit(
      vpnBloc: vpn,
      profileCubit: profile,
      subscriptionItemCubit: _FakeSubscriptionItemCubit(),
      delayProbe: () => (tag) {
        asked.add(tag);
        final c = Completer<NodeDelay>();
        pending.add((tag: tag, reply: c));
        return c.future;
      },
      verdicts: verdicts,
    );
  }

  final vpn = _FakeVpnBloc();
  final profile = _FakeProfileCubit();
  final verdicts = LatencyVerdicts()..useScope((1, true));
  final asked = <String>[];
  final pending = <({String tag, Completer<NodeDelay> reply})>[];
  late final GroupCubit cubit;

  /// 让挂着的 [tag] 这个请求以 [result] 回来（同名的取最早发出、还没回来的那个）。
  void reply(String tag, NodeDelay result) {
    final p = pending.firstWhere((p) => p.tag == tag && !p.reply.isCompleted);
    p.reply.complete(result);
  }

  /// 让现在还挂着的请求全部以「没测成」回来：一轮测速要等在途请求都回来才结束，
  /// 「退不退回整组测速」在那之后才决定，断言要放在这一步之后。
  void finishPending() {
    for (final p in [...pending]) {
      if (!p.reply.isCompleted) p.reply.complete(const NodeDelayUnknown());
    }
  }

  /// 退回整组测速时 onFallback 被调用的次数。
  int fallbacks = 0;

  void test(String group) => cubit.testGroup(groupTag: group, onFallback: () => fallbacks++);

  bool failed(String node) => verdicts.timedOut('g', urlTestTime: 0, node: node);

  Iterable<VpnUrlTest> get urlTests => vpn.events.whereType<VpnUrlTest>();
}

void main() {
  // 11 个节点：同时最多测 10 个，第 11 个要等前面有一个回来才发
  final nodes = [for (var i = 0; i < 11; i++) 'node-$i'];

  group('轮次作废', () {
    test('轮次作废：同一分组又测了一次，上一轮晚回来的「测不通」不写进结论', () async {
      final t = _Rig([_group('proxy', nodes)]);
      addTearDown(t.cubit.close);
      t.test('proxy');
      await pumpEventQueue();
      final first = [...t.pending];
      t.test('proxy');
      await pumpEventQueue();
      // 上一轮 node-0 的请求现在才回来：测不通
      t.reply('node-0', const NodeDelayFailed());
      await pumpEventQueue();
      expect(t.failed('node-0'), isFalse, reason: '上一轮的「测不通」写进了新一轮的结论');
      // 上一轮剩下的请求都没测成，上一轮到此结束：不退回整组测速。新一轮的请求还挂着
      for (final p in first.where((p) => !p.reply.isCompleted)) {
        p.reply.complete(const NodeDelayUnknown());
      }
      await pumpEventQueue();
      expect(t.urlTests, isEmpty, reason: '作废的一轮退回了整组测速');
      expect(t.fallbacks, 0, reason: '作废的一轮登记了整组测速的估算');
    });

    test('轮次作废：连接断开以后，在途请求回来不写结论、不再领新节点、不退回整组测速', () async {
      final t = _Rig([_group('proxy', nodes)]);
      addTearDown(t.cubit.close);
      t.test('proxy');
      await pumpEventQueue();
      expect(t.asked, hasLength(10), reason: '前提：同时最多 10 个');
      t.vpn.push(t.vpn.state.copyWith(proxyState: const ProxyStopped()));
      await pumpEventQueue();
      t.reply('node-0', const NodeDelayOk(80));
      t.reply('node-1', const NodeDelayFailed());
      t.finishPending();
      await pumpEventQueue();
      expect(t.asked, isNot(contains('node-10')), reason: '断开以后还在对剩下的节点发请求');
      expect(t.failed('node-1'), isFalse, reason: '断开以后的「测不通」写进了结论');
      expect(t.urlTests, isEmpty, reason: '断开以后把整组测速发给了内核');
      expect(t.fallbacks, 0);
    });

    test('轮次作废：断开又连上以后，上一条连接的在途请求回来不写结论、不退回整组测速', () async {
      final t = _Rig([_group('proxy', nodes)]);
      addTearDown(t.cubit.close);
      t.test('proxy');
      await pumpEventQueue();
      t.vpn.push(t.vpn.state.copyWith(proxyState: const ProxyStopping()));
      await pumpEventQueue();
      t.vpn.push(t.vpn.state.copyWith(proxyState: const ProxyStarted()));
      await pumpEventQueue();
      t.reply('node-0', const NodeDelayOk(80));
      t.reply('node-1', const NodeDelayFailed());
      t.finishPending();
      await pumpEventQueue();
      expect(t.asked, isNot(contains('node-10')), reason: '重连以后上一轮还在发请求');
      expect(t.failed('node-1'), isFalse, reason: '上一条连接的「测不通」写进了结论');
      expect(t.urlTests, isEmpty, reason: '上一条连接的一轮退回了整组测速');
      expect(t.fallbacks, 0);
    });

    test('轮次作废：换了订阅以后，在途请求回来不写结论、不退回整组测速', () async {
      final t = _Rig([_group('proxy', nodes)]);
      addTearDown(t.cubit.close);
      t.test('proxy');
      await pumpEventQueue();
      t.profile.current = const ProfileState(profileId: 2);
      t.reply('node-0', const NodeDelayOk(80));
      t.reply('node-1', const NodeDelayFailed());
      t.finishPending();
      await pumpEventQueue();
      expect(t.asked, isNot(contains('node-10')), reason: '换订阅以后上一轮还在发请求');
      expect(t.failed('node-1'), isFalse, reason: '上一个订阅的「测不通」写进了结论');
      expect(t.urlTests, isEmpty, reason: '上一个订阅的一轮退回了整组测速');
      expect(t.fallbacks, 0);
    });

    test('轮次作废：cubit 关了以后，在途请求回来不写结论、不退回整组测速', () async {
      final t = _Rig([_group('proxy', nodes)]);
      t.test('proxy');
      await pumpEventQueue();
      await t.cubit.close();
      t.reply('node-0', const NodeDelayOk(80));
      t.reply('node-1', const NodeDelayFailed());
      t.finishPending();
      await pumpEventQueue();
      expect(t.asked, isNot(contains('node-10')), reason: '关闭以后还在发请求');
      expect(t.failed('node-1'), isFalse, reason: '关闭以后的「测不通」写进了结论');
      expect(t.urlTests, isEmpty, reason: '关闭以后退回了整组测速');
      expect(t.fallbacks, 0);
    });
  });

  test('对照：没有作废的一轮测不成，退回一次整组测速', () async {
    final t = _Rig([_group('proxy', nodes)]);
    addTearDown(t.cubit.close);
    t.test('proxy');
    await pumpEventQueue();
    t.finishPending();
    await pumpEventQueue();
    expect(t.urlTests, hasLength(1));
    expect(t.fallbacks, 1);
  });

  test('两个分组同时测速：互不作废，两边都测完、都写结论', () async {
    final t = _Rig([_group('g', ['node-a', 'node-b']), _group('h', ['node-c'])]);
    addTearDown(t.cubit.close);
    t.cubit.testGroup(groupTag: 'g');
    await pumpEventQueue();
    t.cubit.testGroup(groupTag: 'h');
    await pumpEventQueue();
    t.reply('node-a', const NodeDelayFailed());
    t.reply('node-b', const NodeDelayOk(80));
    t.reply('node-c', const NodeDelayFailed());
    await pumpEventQueue();
    expect(t.asked, ['node-a', 'node-b', 'node-c']);
    expect(t.failed('node-a'), isTrue);
    expect(t.failed('node-c'), isTrue);
    expect(t.urlTests, isEmpty);
  });
}
