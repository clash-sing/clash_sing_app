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
  _FakeProfileCubit(this._state)
    : super(vpnBloc: _FakeVpnBloc(), initialProfileId: 0);

  final ProfileState _state;

  @override
  ProfileState get state => _state;
}

class _FakeSubscriptionItemCubit extends SubscriptionItemCubit {
  _FakeSubscriptionItemCubit(this._state);

  final SubscriptionItemsState _state;

  @override
  SubscriptionItemsState get state => _state;

  @override
  Future<void> ensureLoaded(int profileId) async {}
}

void main() {
  test('未启动时为空状态', () {
    final cubit = GroupCubit(
      vpnBloc: _FakeVpnBloc(),
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(
        const SubscriptionItemsState(),
      ),
    );
    addTearDown(cubit.close);

    expect(cubit.state.groups, isEmpty);
    expect(cubit.state.defaultGroup, isNull);
  });

  test('selectOutbound 转发 VpnOutboundChanged 事件', () {
    final vpn = _FakeVpnBloc();
    final cubit = GroupCubit(
      vpnBloc: vpn,
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(
        const SubscriptionItemsState(),
      ),
    );
    addTearDown(cubit.close);

    cubit.selectOutbound('proxy', 'node');

    expect(vpn.events.single, isA<VpnOutboundChanged>());
  });

  test('切换到运行中但无订阅数据时保持空状态', () async {
    final vpn = _FakeVpnBloc();
    final cubit = GroupCubit(
      vpnBloc: vpn,
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(
        const SubscriptionItemsState(),
      ),
    );
    addTearDown(cubit.close);

    vpn.push(const VpnState(proxyState: ProxyStarted()));
    await pumpEventQueue();

    expect(cubit.state.groups, isEmpty);
  });

  group('testGroup：逐个节点测速', () {
    ClientGroupItem item(String tag, [String type = 'shadowsocks']) =>
        ClientGroupItem(tag: tag, type: type, urlTestTime: 0, urlTestDelay: 0);
    final groups = [
      ClientGroup(
        tag: 'proxy',
        type: 'selector',
        selectable: true,
        selected: 'node-a',
        isExpand: false,
        items: [item('node-a'), item('auto', 'urltest')],
      ),
      ClientGroup(
        tag: 'auto',
        type: 'urltest',
        selectable: false,
        selected: 'node-b',
        isExpand: false,
        items: [item('node-b')],
      ),
    ];

    ({_FakeVpnBloc vpn, GroupCubit cubit, LatencyVerdicts verdicts, List<String> asked}) build(
      NodeDelay Function(String tag) answer,
    ) {
      final vpn = _FakeVpnBloc()..push(VpnState(proxyState: const ProxyStarted(), groups: groups));
      final verdicts = LatencyVerdicts()..useScope((1, true));
      final asked = <String>[];
      final cubit = GroupCubit(
        vpnBloc: vpn,
        profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
        subscriptionItemCubit: _FakeSubscriptionItemCubit(const SubscriptionItemsState()),
        delayProbe: () => (tag) async {
          asked.add(tag);
          return answer(tag);
        },
        verdicts: verdicts,
      );
      addTearDown(cubit.close);
      return (vpn: vpn, cubit: cubit, verdicts: verdicts, asked: asked);
    }

    test('测嵌套分组里的每个节点；测不通的马上记为超时，不走内核整组测速', () async {
      final t = build((tag) => tag == 'node-a' ? const NodeDelayFailed() : const NodeDelayOk(90));
      t.cubit.testGroup(groupTag: 'proxy');
      await pumpEventQueue();

      expect(t.asked, ['node-a', 'node-b']);
      expect(t.verdicts.timedOut('proxy', urlTestTime: 0, node: 'node-a'), isTrue);
      expect(t.verdicts.timedOut('proxy', urlTestTime: 0, node: 'node-b'), isFalse);
      expect(t.vpn.events.whereType<VpnUrlTest>(), isEmpty);
    });

    test('上一次测不通、这次重新测：先撤下上一次的超时', () async {
      final t = build((_) => const NodeDelayOk(90));
      t.verdicts.markNodeFailed('node-a');
      t.cubit.testGroup(groupTag: 'proxy');
      await pumpEventQueue();
      expect(t.verdicts.timedOut('proxy', urlTestTime: 0, node: 'node-a'), isFalse);
    });

    test('逐个测速测不成（Clash API 连不上）：退回内核整组测速', () async {
      final t = build((_) => const NodeDelayUnknown());
      t.cubit.testGroup(groupTag: 'proxy');
      await pumpEventQueue();
      expect(t.vpn.events.whereType<VpnUrlTest>().single.group, 'proxy');
    });

    test('分组里找不到节点：退回内核整组测速', () async {
      final t = build((_) => const NodeDelayOk(1));
      t.cubit.testGroup(groupTag: 'missing');
      await pumpEventQueue();
      expect(t.asked, isEmpty);
      expect(t.vpn.events.whereType<VpnUrlTest>().single.group, 'missing');
    });
  });
}
