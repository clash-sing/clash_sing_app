import 'dart:async';

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/utils/node_delay_test.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 连上后，当前用的是自动选择组、内核还没有测速结果时，App 自己逐个测一次，让内核早点
/// 换到能用的节点。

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

  int profileId = 1;

  @override
  ProfileState get state => ProfileState(profileId: profileId);
}

class _FakeSubscriptionItemCubit extends SubscriptionItemCubit {
  /// 两个订阅的内容一样：节点常常同名。
  @override
  SubscriptionItemsState get state => SubscriptionItemsState(
    items: {
      for (final id in [1, 2]) id: SubscriptionItemEntry(
        singBox: SingBox.fromJson({
          'dns': <String, dynamic>{},
          'inbounds': <dynamic>[],
          'route': {'final': 'proxy'},
          'outbounds': [
            {
              'type': 'selector',
              'tag': 'proxy',
              'outbounds': ['auto', 'node-0'],
            },
          ],
        }),
        syncStatus: SyncStatus.success,
      ),
    },
  );

  @override
  Future<void> ensureLoaded(int profileId) async {}
}

/// 12 个节点：同时最多测 10 个，后两个要等前面的回来才轮到。
final _nodes = [for (var i = 0; i < 12; i++) 'node-$i'];

ClientGroupItem _item(String tag, {String type = 'shadowsocks', int time = 0}) =>
    ClientGroupItem(tag: tag, type: type, urlTestTime: time, urlTestDelay: time == 0 ? 0 : 80);

/// 选择组 proxy（选中 [selected]）里有自动选择组 auto；[tested] 是已经有测速结果的节点。
/// auto 正在用 [using]，不写时和内核一样：有测速结果的里面选，都没有就用第一个。
List<ClientGroup> _groups({String selected = 'auto', Set<String> tested = const {}, String? using}) => [
  ClientGroup(
    tag: 'proxy',
    type: 'selector',
    selectable: true,
    selected: selected,
    isExpand: false,
    items: [_item('auto', type: 'urltest'), _item('node-0')],
  ),
  ClientGroup(
    tag: 'auto',
    type: 'urltest',
    selectable: false,
    selected: using ?? tested.firstOrNull ?? 'node-0',
    isExpand: false,
    items: [for (final n in _nodes) _item(n, time: tested.contains(n) ? 100 : 0)],
  ),
];

/// 选择组 proxy 选中自动选择组 auto；auto 的成员是 [members]，其中的分组在 [inner] 里。
/// [tested] 是已经有测速结果的节点；auto 正在用第一个成员。
List<ClientGroup> _nestedGroups(
  List<String> members,
  List<({String tag, String type, String selected, List<String> members})> inner, {
  Set<String> tested = const {},
}) {
  final types = {'auto': 'urltest', 'DIRECT': 'direct', for (final g in inner) g.tag: g.type};
  return [
    for (final g in [
      (tag: 'proxy', type: 'selector', selected: 'auto', members: ['auto']),
      (tag: 'auto', type: 'urltest', selected: members.first, members: members),
      ...inner,
    ])
      ClientGroup(
        tag: g.tag,
        type: g.type,
        selectable: g.type == 'selector',
        selected: g.selected,
        isExpand: false,
        items: [
          for (final m in g.members)
            _item(m, type: types[m] ?? 'shadowsocks', time: tested.contains(m) ? 100 : 0),
        ],
      ),
  ];
}

/// 自动选择组的成员是两个手动选择组，各自选中最后一个节点。
List<ClientGroup> _twoSelectors({Set<String> tested = const {}}) => _nestedGroups(
  ['s1', 's2'],
  [
    (tag: 's1', type: 'selector', selected: 'node-5', members: _nodes.sublist(0, 6)),
    (tag: 's2', type: 'selector', selected: 'node-11', members: _nodes.sublist(6)),
  ],
  tested: tested,
);

class _Rig {
  _Rig() {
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
    addTearDown(cubit.close);
  }

  final vpn = _FakeVpnBloc();
  final profile = _FakeProfileCubit();
  final verdicts = LatencyVerdicts(settleOrder: Duration.zero)..useScope((1, true));
  final asked = <String>[];
  final pending = <({String tag, Completer<NodeDelay> reply})>[];
  late final GroupCubit cubit;

  Future<void> push(ProxyState state, [List<ClientGroup>? groups]) {
    vpn.push(VpnState(proxyState: state, groups: groups));
    return pumpEventQueue();
  }

  Future<void> reply(String tag, NodeDelay result) {
    pending.firstWhere((p) => p.tag == tag && !p.reply.isCompleted).reply.complete(result);
    return pumpEventQueue();
  }

  bool failed(String node) => verdicts.timedOut('auto', urlTestTime: 0, node: node);

  Iterable<VpnUrlTest> get urlTests => vpn.events.whereType<VpnUrlTest>();
}

void main() {
  setUp(SettingsStorage.mockInit);

  test('连上后正用自动选择组：马上逐个测它的节点', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups());
    expect(t.asked, _nodes.take(10));
  });

  test('有一个节点测通就不再发起新的：余下的由内核自己那一轮测完', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups());
    await t.reply('node-3', const NodeDelayOk(80));
    await t.reply('node-0', const NodeDelayFailed());
    expect(t.asked, _nodes.take(10));
  });

  test('都还没测通：接着测后面的节点', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups());
    await t.reply('node-0', const NodeDelayFailed());
    expect(t.asked, _nodes.take(11));
  });

  test('测不通的不标「超时」：用户没有点测速', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups());
    await t.reply('node-0', const NodeDelayFailed());
    expect(t.failed('node-0'), isFalse);
  });

  test('用户在这期间点了测速：在途的请求归用户那一轮，测不通的标「超时」', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups());
    t.cubit.testGroup(groupTag: 'auto');
    await pumpEventQueue();
    await t.reply('node-3', const NodeDelayOk(80));
    await t.reply('node-0', const NodeDelayFailed());
    expect(t.failed('node-0'), isTrue);
    expect(t.asked, _nodes, reason: '用户点的测速要测完全部节点，每个只测一次');
  });

  test('接口没测成：不退回内核的整组测速，内核连上后自己就在测', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups());
    for (final p in [...t.pending]) {
      p.reply.complete(const NodeDelayUnknown());
    }
    await pumpEventQueue();
    expect(t.asked, _nodes.take(10));
    expect(t.urlTests, isEmpty);
  });

  test('手动选了节点：不测', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups(selected: 'node-0'));
    expect(t.asked, isEmpty);
  });

  test('内核已经有测速结果（例如 VPN 早就连着、刚打开 App）：不测', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups(tested: {'node-5'}));
    expect(t.asked, isEmpty);
  });

  test('正在用的节点没有测速结果，别的节点有（别的自动选择组先测完，两组有相同的节点）：照样测', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups(tested: {'node-5'}, using: 'node-0'));
    expect(t.asked, _nodes.take(10));
  });

  test('用户在这期间改选了节点：不再发起新的', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups());
    await t.push(const ProxyStarted(), _groups(selected: 'node-0'));
    await t.reply('node-0', const NodeDelayFailed());
    expect(t.asked, _nodes.take(10));
  });

  test('正在用的节点已经有了结果（内核自己测出来的）：不再发起新的', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups());
    await t.push(const ProxyStarted(), _groups(tested: {'node-5'}));
    await t.reply('node-0', const NodeDelayFailed());
    expect(t.asked, _nodes.take(10));
  });

  test('连上时用的是手动选的节点，内核还没测完就改选自动选择组：照样测', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups(selected: 'node-0'));
    await t.push(const ProxyStarted(), _groups());
    expect(t.asked, _nodes.take(10));
  });

  test('组里有直连：不测它。它多半最先测通，测了流量就会改走直连', () async {
    final t = _Rig();
    await t.push(
      const ProxyStarted(),
      _nestedGroups(
        ['node-0', 'DIRECT', 's1', 'node-1'],
        [(tag: 's1', type: 'selector', selected: 'DIRECT', members: ['DIRECT', 'node-2'])],
      ),
    );
    expect(t.asked, ['node-0', 'node-1']);
  });

  test('测的时候节点列表不重排，测完再排：结果一个一个回来，列表不能在手指下面跳', () async {
    final t = _Rig();
    expect(t.verdicts.testing, isFalse);
    await t.push(const ProxyStarted(), _groups());
    await t.reply('node-3', const NodeDelayOk(80));
    expect(t.verdicts.testing, isTrue);
    for (final n in _nodes.take(10).where((n) => n != 'node-3')) {
      await t.reply(n, const NodeDelayFailed());
    }
    await Future<void>.delayed(Duration.zero);
    expect(t.verdicts.testing, isFalse);
  });

  test('同一次连接只测一次；断开再连上，重新测', () async {
    final t = _Rig();
    await t.push(const ProxyStarted(), _groups());
    await t.reply('node-0', const NodeDelayOk(80));
    await t.push(const ProxyStarted(), _groups(tested: {'node-0'}));
    await t.push(const ProxyStarted(), _groups());
    expect(t.asked, _nodes.take(10), reason: '分组状态每次推送都会重算，不能每次都测');

    await t.push(const ProxyStopped());
    await t.push(const ProxyStarted(), _groups());
    expect(t.asked, [..._nodes.take(10), ..._nodes.take(10)]);
  });

  test('内核重启没有经过「已停止」：上一次连接留下的分组不算，等新的分组来了再测', () async {
    final t = _Rig();
    final old = _groups(tested: {'node-5'});
    await t.push(const ProxyStarted(), old);
    await t.push(const ProxyStarting(), old);
    await t.push(const ProxyStarted(), old);
    expect(t.asked, isEmpty);
    await t.push(const ProxyStarted(), _groups());
    expect(t.asked, _nodes.take(10));
  });

  group('自动选择组里有手动选择组', () {
    test('只测它选中的节点：没选中的测通了也不会被用上', () async {
      final t = _Rig();
      await t.push(const ProxyStarted(), _twoSelectors());
      expect(t.asked, ['node-5', 'node-11'], reason: '自动一轮应当只测手动选择组选中的节点');
    });

    test('没选中的节点有测速结果：照样测', () async {
      final t = _Rig();
      await t.push(const ProxyStarted(), _twoSelectors(tested: {'node-0'}));
      expect(t.asked, ['node-5', 'node-11'], reason: '没选中的节点的测速结果不应当挡住自动一轮');
    });

    test('正在用的节点有测速结果：不测', () async {
      final t = _Rig();
      await t.push(const ProxyStarted(), _twoSelectors(tested: {'node-5'}));
      expect(t.asked, isEmpty);
    });

    test('选中的成员也是分组：手动选择组接着只看选中的，自动选择组展开全部成员', () async {
      final t = _Rig();
      await t.push(
        const ProxyStarted(),
        _nestedGroups(
          ['node-0', 's1', 's2'],
          [
            (tag: 's1', type: 'selector', selected: 's3', members: ['node-1', 's3']),
            (tag: 's2', type: 'selector', selected: 'u1', members: ['node-2', 'u1']),
            (tag: 's3', type: 'selector', selected: 'node-4', members: ['node-3', 'node-4']),
            (tag: 'u1', type: 'urltest', selected: 'node-5', members: ['node-5', 'node-6']),
          ],
        ),
      );
      expect(t.asked, ['node-0', 'node-4', 'node-5', 'node-6'], reason: '每一层手动选择组都应当只看选中的成员');
    });

    test('找不到选中的成员：这个组不算，别的照测', () async {
      final t = _Rig();
      await t.push(
        const ProxyStarted(),
        _nestedGroups(
          ['s1', 'node-2'],
          [(tag: 's1', type: 'selector', selected: '', members: ['node-0', 'node-1'])],
        ),
      );
      expect(t.asked, ['node-2'], reason: '找不到选中的成员时这个组不应当有节点要测');
    });

    test('一个要测的节点都没有：什么都不做', () async {
      final t = _Rig();
      await t.push(
        const ProxyStarted(),
        _nestedGroups(
          ['s1'],
          [(tag: 's1', type: 'selector', selected: '', members: ['node-0', 'node-1'])],
        ),
      );
      expect(t.asked, isEmpty, reason: '没有可测的节点时不应当发起测速');
      expect(t.urlTests, isEmpty);
    });

    test('用户在这期间改选了其中一个手动选择组：不再发起新的', () async {
      /// 12 个手动选择组，第 i 个选中 node-i；[last] 是最后一个组选中的节点。
      List<ClientGroup> groups({String last = 'node-11'}) => _nestedGroups(
        [for (var i = 0; i < 12; i++) 's$i'],
        [
          for (var i = 0; i < 12; i++)
            (tag: 's$i', type: 'selector', selected: i == 11 ? last : 'node-$i', members: ['node-$i', 'other-$i']),
        ],
      );
      final t = _Rig();
      await t.push(const ProxyStarted(), groups());
      expect(t.asked, _nodes.take(10));
      await t.push(const ProxyStarted(), groups(last: 'other-11'));
      await t.reply('node-0', const NodeDelayFailed());
      expect(t.asked, _nodes.take(10), reason: '改选了手动选择组以后，自动一轮不应当再发起新的请求');
    });

    test('里面的自动选择组自己换了节点、没在用的节点有了结果：接着测后面的节点', () async {
      List<ClientGroup> groups({String inner = 'node-11', Set<String> tested = const {}}) =>
          _nestedGroups(
            [..._nodes.take(10), 's1', 'u1'],
            [
              (tag: 's1', type: 'selector', selected: 'node-10', members: ['other-10', 'node-10']),
              (tag: 'u1', type: 'urltest', selected: inner, members: ['node-11', 'node-12']),
            ],
            tested: tested,
          );
      final t = _Rig();
      await t.push(const ProxyStarted(), groups());
      expect(t.asked, _nodes.take(10));
      await t.push(const ProxyStarted(), groups(inner: 'node-12', tested: {'node-3', 'node-12'}));
      await t.reply('node-0', const NodeDelayFailed());
      expect(t.asked, _nodes.take(11), reason: '要测的节点没有变，自动一轮应当照常往下测');
    });

    test('用户点的测速：仍测全部成员', () async {
      final t = _Rig();
      await t.push(const ProxyStarted(), _twoSelectors());
      t.cubit.testGroup(groupTag: 'auto');
      await pumpEventQueue();
      for (final p in [...t.pending]) {
        p.reply.complete(const NodeDelayFailed());
      }
      await pumpEventQueue();
      expect(t.asked.toSet(), _nodes.toSet());
    });
  });

  group('自动一轮启动前已经有在途的请求', () {
    /// 内核重启没有经过「已停止」，上一次连接的分组（[old]）还留着。
    Future<_Rig> restarted(List<ClientGroup> old) async {
      final t = _Rig();
      await t.push(const ProxyStarted(), old);
      await t.push(const ProxyStarting(), old);
      await t.push(const ProxyStarted(), old);
      expect(t.asked, isEmpty);
      return t;
    }

    test('用户先点了测速：那一轮照常测完，测不通的标「超时」', () async {
      final t = await restarted(_groups(tested: {'node-5'}));
      t.cubit.testGroup(groupTag: 'auto');
      await pumpEventQueue();
      await t.push(const ProxyStarted(), _groups());
      await t.reply('node-3', const NodeDelayOk(80));
      await t.reply('node-0', const NodeDelayFailed());
      expect(t.asked, _nodes, reason: '自动一轮不应当打断用户点的测速');
      for (final n in _nodes.where((n) => n != 'node-0' && n != 'node-3')) {
        await t.reply(n, const NodeDelayFailed());
      }
      expect(_nodes.where(t.failed), _nodes.where((n) => n != 'node-3'));

      await t.push(const ProxyStarted(), _groups());
      expect(t.asked, _nodes, reason: '这次连接不再补测');
    });

    test('用户先点了测速，手动选择组选中的节点还没轮到：也不打断', () async {
      List<ClientGroup> groups({Set<String> tested = const {}}) => _nestedGroups(
        ['s1'],
        [(tag: 's1', type: 'selector', selected: 'node-11', members: _nodes)],
        tested: tested,
      );
      final t = await restarted(groups(tested: {'node-11'}));
      t.cubit.testGroup(groupTag: 'auto');
      await pumpEventQueue();
      await t.push(const ProxyStarted(), groups());
      expect(t.asked, _nodes.take(10), reason: '自动一轮不应当打断用户点的测速');
      for (final n in _nodes) {
        await t.reply(n, const NodeDelayFailed());
      }
      expect(t.asked, _nodes);
      expect(_nodes.where(t.failed), _nodes);
    });

    test('在途的是上一条连接的请求：不算，照样测', () async {
      final t = _Rig();
      final old = _groups(tested: {'node-5'});
      await t.push(const ProxyStarted(), old);
      t.cubit.testGroup(groupTag: 'auto');
      await t.push(const ProxyStarting(), old);
      await t.push(const ProxyStarted(), _groups());
      expect(t.asked, [..._nodes.take(10), ..._nodes.take(10)]);
    });

    test('在途的是另一个订阅的请求：不算，照样测', () async {
      final t = await restarted(_groups(tested: {'node-5'}));
      t.cubit.testGroup(groupTag: 'auto');
      t.profile.profileId = 2;
      await t.push(const ProxyStarted(), _groups());
      expect(t.asked, [..._nodes.take(10), ..._nodes.take(10)]);
    });
  });
}
