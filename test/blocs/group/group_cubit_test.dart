import 'dart:async';

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/utils/node_delay_test.dart';
import 'package:flutter/foundation.dart';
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

class _SwitchingProfileCubit extends ProfileCubit {
  _SwitchingProfileCubit() : super(vpnBloc: _FakeVpnBloc(), initialProfileId: 1);

  void push(int id) => emit(ProfileState(profileId: id));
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
  setUp(SettingsStorage.mockInit);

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

  test('连着时记下各个手动选择组选着的节点，只属于当前订阅；断开后留着', () async {
    final vpn = _FakeVpnBloc();
    final cubit = GroupCubit(
      vpnBloc: vpn,
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(const SubscriptionItemsState()),
    );
    addTearDown(cubit.close);
    ClientGroup selecting(String tag, String type, String selected) =>
        ClientGroup(tag: tag, type: type, selectable: true, selected: selected, isExpand: false, items: const []);

    for (final node in ['node-a', 'node-b']) {
      vpn.push(
        VpnState(
          proxyState: const ProxyStarted(),
          groups: [
            selecting('proxy', 'selector', node),
            selecting('video', 'selector', 'proxy'),
            selecting('auto', 'urltest', 'node-a'),
          ],
        ),
      );
      await pumpEventQueue();
      expect(SettingsStorage().selectedOutboundsFor(1), {'proxy': node, 'video': 'proxy'});
    }
    vpn.push(const VpnState());
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(1), {'proxy': 'node-b', 'video': 'proxy'});
    expect(SettingsStorage().selectedOutboundsFor(2), isEmpty);
  });

  test('连着时换了订阅：内核重启、分组换成新的之前，不把上一个订阅选着的节点记到新订阅名下', () async {
    ClientGroup selecting(String node) => ClientGroup(
      tag: 'proxy', type: 'selector', selectable: true, selected: node, isExpand: false, items: const [], //
    );
    final old = [selecting('node-a')];
    final vpn = _FakeVpnBloc()..push(VpnState(proxyState: const ProxyStarted(), groups: old));
    final profile = _SwitchingProfileCubit();
    final cubit = GroupCubit(
      vpnBloc: vpn,
      profileCubit: profile,
      subscriptionItemCubit: _FakeSubscriptionItemCubit(const SubscriptionItemsState()),
    );
    addTearDown(cubit.close);
    expect(SettingsStorage().selectedOutboundsFor(1), {'proxy': 'node-a'});

    profile.push(2);
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(2), isEmpty);
    vpn.push(VpnState(proxyState: const ProxyStarting(), groups: old));
    vpn.push(VpnState(proxyState: const ProxyStarted(), groups: old));
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(2), isEmpty, reason: '分组还是上一次连接留下的');
    vpn.push(VpnState(proxyState: const ProxyStarted(), groups: [selecting('node-b')]));
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(2), {'proxy': 'node-b'});
  });

  test('macOS 上换订阅不断开连接：照样记下新订阅选着的节点', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    ClientGroup selecting(String node) => ClientGroup(
      tag: 'proxy', type: 'selector', selectable: true, selected: node, isExpand: false, items: const [], //
    );
    final vpn = _FakeVpnBloc()..push(VpnState(proxyState: const ProxyStarted(), groups: [selecting('node-c')]));
    final profile = _SwitchingProfileCubit();
    final cubit = GroupCubit(
      vpnBloc: vpn,
      profileCubit: profile,
      subscriptionItemCubit: _FakeSubscriptionItemCubit(const SubscriptionItemsState()),
    );
    addTearDown(cubit.close);
    vpn.push(VpnState(proxyState: const ProxyStarted(), groups: [selecting('node-a')]));
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(1), {'proxy': 'node-a'}, reason: '同一个订阅内换节点照常记');
    profile.push(2);
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(2), isEmpty, reason: '分组还是上一个订阅的');
    vpn.push(VpnState(proxyState: const ProxyStarted(), groups: [selecting('node-b')]));
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(2), {'proxy': 'node-b'});
  });

  test('macOS 上没连着时换订阅：连上后记到新订阅名下', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final vpn = _FakeVpnBloc();
    final profile = _SwitchingProfileCubit();
    final cubit = GroupCubit(
      vpnBloc: vpn,
      profileCubit: profile,
      subscriptionItemCubit: _FakeSubscriptionItemCubit(const SubscriptionItemsState()),
    );
    addTearDown(cubit.close);
    profile.push(2);
    await pumpEventQueue();
    vpn.push(
      VpnState(
        proxyState: const ProxyStarted(),
        groups: [
          ClientGroup(tag: 'proxy', type: 'selector', selectable: true, selected: 'node-b', isExpand: false, items: const []),
        ],
      ),
    );
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(1), isEmpty);
    expect(SettingsStorage().selectedOutboundsFor(2), {'proxy': 'node-b'});
  });

  test('主页叫人先更新订阅的两种失败（配置起不来、配置文件读不到）：不再记着选的节点，更新不能被它拦住；别的原因没连上时留着', () async {
    final vpn = _FakeVpnBloc();
    final cubit = GroupCubit(
      vpnBloc: vpn,
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(const SubscriptionItemsState()),
    );
    addTearDown(cubit.close);
    SettingsStorage().rememberSelectedOutbounds(1, {'proxy': 'node-a'});

    vpn.push(const VpnState(proxyState: ProxyStopped(errMessage: 'start inbound: bind: address already in use')));
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(1), {'proxy': 'node-a'});

    for (final message in [
      'initialize outbound[3]: unknown obfs type: foo',
      'read config at profile_1.json: open profile_1.json: no such file or directory',
    ]) {
      SettingsStorage().rememberSelectedOutbounds(1, {'proxy': 'node-a'});
      vpn.push(VpnState(proxyState: ProxyStopped(errMessage: message)));
      await pumpEventQueue();
      expect(SettingsStorage().selectedOutboundsFor(1), isEmpty, reason: message);
    }
  });

  test('配置起不来以后换到别的订阅：更新都不被选着的节点拦住，各个订阅原来选着的节点都留着', () async {
    final vpn = _FakeVpnBloc();
    final profile = _SwitchingProfileCubit();
    final cubit = GroupCubit(
      vpnBloc: vpn,
      profileCubit: profile,
      subscriptionItemCubit: _FakeSubscriptionItemCubit(const SubscriptionItemsState()),
    );
    addTearDown(cubit.close);
    SettingsStorage().rememberSelectedOutbounds(2, {'proxy': 'node-b'});
    SettingsStorage().rememberSelectedOutbounds(1, {'proxy': 'node-a'});

    vpn.push(const VpnState(proxyState: ProxyStopped(errMessage: 'initialize outbound[3]: unknown obfs type: foo')));
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(1), isEmpty);

    // 换订阅时上一次的报错还在状态里
    profile.push(2);
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(2), isEmpty);
    expect(SettingsStorage().everSelectedOutboundsFor(2), {'proxy': 'node-b'}, reason: '订阅 2 的记录被清掉了');
    expect(SettingsStorage().everSelectedOutboundsFor(1), {'proxy': 'node-a'}, reason: '订阅 1 的记录被清掉了');

    vpn.push(
      VpnState(
        proxyState: const ProxyStarted(),
        groups: [
          ClientGroup(tag: 'proxy', type: 'selector', selectable: true, selected: 'node-c', isExpand: false, items: const []),
        ],
      ),
    );
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(2), {'proxy': 'node-c'}, reason: '连上后照常记下');
    expect(SettingsStorage().everSelectedOutboundsFor(1), {'proxy': 'node-a'});
  });

  test('没有记过选着的节点时配置起不来：不出错，仍然算没有记过', () async {
    final vpn = _FakeVpnBloc();
    final cubit = GroupCubit(
      vpnBloc: vpn,
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(const SubscriptionItemsState()),
    );
    addTearDown(cubit.close);

    vpn.push(const VpnState(proxyState: ProxyStopped(errMessage: 'initialize outbound[3]: unknown obfs type: foo')));
    await pumpEventQueue();
    expect(SettingsStorage().selectedOutboundsFor(1), isEmpty);
    expect(SettingsStorage().everSelectedOutboundsFor(1), isNull);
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

    group('测不通时内核里还留着上一次测通的记录', () {
      List<ClientGroup> withRecord(int time) => [
        ClientGroup(
          tag: 'proxy',
          type: 'selector',
          selectable: true,
          selected: 'node-a',
          isExpand: false,
          items: [ClientGroupItem(tag: 'node-a', type: 'shadowsocks', urlTestTime: time, urlTestDelay: 88)],
        ),
      ];

      test('旧记录不遮住「超时」；之后时间不同的新记录照常算测通', () async {
        final t = build((_) => const NodeDelayFailed());
        t.vpn.push(VpnState(proxyState: const ProxyStarted(), groups: withRecord(100)));
        t.cubit.testGroup(groupTag: 'proxy');
        await pumpEventQueue();
        expect(
          t.verdicts.timedOut('proxy', urlTestTime: 100, node: 'node-a'),
          isTrue,
          reason: '本轮测不通，上一次的延迟记录遮住了「超时」',
        );
        expect(t.verdicts.timedOut('proxy', urlTestTime: 101, node: 'node-a'), isFalse);
      });

      test('测速期间推来了新记录：节点已经测通，不写「超时」', () async {
        // 界面进程被系统冻结时内核照常测完：恢复后先收到新记录，再轮到已经过期的等待
        late final ({_FakeVpnBloc vpn, GroupCubit cubit, LatencyVerdicts verdicts, List<String> asked}) t;
        t = build((_) {
          t.vpn.push(VpnState(proxyState: const ProxyStarted(), groups: withRecord(200)));
          return const NodeDelayFailed();
        });
        t.vpn.push(VpnState(proxyState: const ProxyStarted(), groups: withRecord(100)));
        t.cubit.testGroup(groupTag: 'proxy');
        await pumpEventQueue();
        expect(t.verdicts.timedOut('proxy', urlTestTime: 200, node: 'node-a'), isFalse);
        expect(t.verdicts.timedOut('proxy', urlTestTime: 100, node: 'node-a'), isTrue);
      });

      test('测不成：不写结论，旧记录照常显示', () async {
        final t = build((_) => const NodeDelayUnknown());
        t.vpn.push(VpnState(proxyState: const ProxyStarted(), groups: withRecord(100)));
        t.cubit.testGroup(groupTag: 'proxy');
        await pumpEventQueue();
        expect(t.verdicts.timedOut('proxy', urlTestTime: 100, node: 'node-a'), isFalse);
      });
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

  /// 页面在 onFallback 里登记整组测速的估算：只有真的发出整组测速时才调用。
  group('testGroup：onFallback 只在退回整组测速时调用', () {
    ClientGroupItem item(String tag) => ClientGroupItem(tag: tag, type: 'shadowsocks', urlTestTime: 0, urlTestDelay: 0);
    final groups = [
      ClientGroup(
        tag: 'proxy',
        type: 'selector',
        selectable: true,
        selected: 'node-a',
        isExpand: false,
        items: [item('node-a'), item('node-b')],
      ),
    ];

    ({_FakeVpnBloc vpn, GroupCubit cubit}) build(Future<NodeDelay> Function(String tag) answer) {
      final vpn = _FakeVpnBloc()..push(VpnState(proxyState: const ProxyStarted(), groups: groups));
      final cubit = GroupCubit(
        vpnBloc: vpn,
        profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
        subscriptionItemCubit: _FakeSubscriptionItemCubit(const SubscriptionItemsState()),
        delayProbe: () => answer,
        verdicts: LatencyVerdicts()..useScope((1, true)),
      );
      addTearDown(cubit.close);
      return (vpn: vpn, cubit: cubit);
    }

    test('逐个测速全部测成：不调用', () async {
      final t = build((_) async => const NodeDelayFailed());
      var calls = 0;
      t.cubit.testGroup(groupTag: 'proxy', onFallback: () => calls++);
      await pumpEventQueue();
      expect(calls, 0);
      expect(t.vpn.events.whereType<VpnUrlTest>(), isEmpty);
    });

    test('中途测不成、退回整组测速：调用一次，在发出整组测速之前', () async {
      final t = build((_) async => const NodeDelayUnknown());
      final urlTestsAtCall = <int>[];
      t.cubit.testGroup(
        groupTag: 'proxy',
        onFallback: () => urlTestsAtCall.add(t.vpn.events.whereType<VpnUrlTest>().length),
      );
      await pumpEventQueue();
      expect(urlTestsAtCall, [0]);
      expect(t.vpn.events.whereType<VpnUrlTest>(), hasLength(1));
    });

    test('分组里找不到节点、直接整组测速：同步调用一次', () {
      final t = build((_) async => const NodeDelayOk(1));
      var calls = 0;
      t.cubit.testGroup(groupTag: 'missing', onFallback: () => calls++);
      expect(calls, 1);
      expect(t.vpn.events.whereType<VpnUrlTest>().single.group, 'missing');
    });

    test('同一分组又测了一次，共用的在途请求测不成：只有新一轮退回整组测速，上一轮的不调用', () async {
      final pending = Completer<NodeDelay>();
      final t = build((tag) => tag == 'node-a' ? pending.future : Future.value(const NodeDelayOk(1)));
      final calls = <String>[];
      t.cubit.testGroup(groupTag: 'proxy', onFallback: () => calls.add('上一轮'));
      await pumpEventQueue();
      t.cubit.testGroup(groupTag: 'proxy', onFallback: () => calls.add('新一轮'));
      await pumpEventQueue();
      pending.complete(const NodeDelayUnknown());
      await pumpEventQueue();
      expect(calls, ['新一轮']);
      expect(t.vpn.events.whereType<VpnUrlTest>(), hasLength(1));
    });
  });
}
