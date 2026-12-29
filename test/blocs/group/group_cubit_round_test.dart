import 'dart:async';

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/latency_verdict.dart';
import 'package:clash_sing_app/src/utils/node_delay_test.dart';
// fake_async 随 flutter_test 一起来（SDK 依赖），不单独声明
// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/noop_flutter_sing_box.dart';

/// 一轮测速的结果只写进发起它的那一轮：连接断开或重连、换了订阅、cubit 关了以后，还在
/// 路上的请求回来也不再写结论、不再发新请求、不再退回整组测速。同一分组又测了一次时，
/// 还在路上的请求归新一轮用。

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
  final verdicts = LatencyVerdicts(settleOrder: Duration.zero)..useScope((1, true));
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
  setUp(SettingsStorage.mockInit);

  // 11 个节点：同时最多测 10 个，第 11 个要等前面有一个回来才发
  final nodes = [for (var i = 0; i < 11; i++) 'node-$i'];

  group('轮次作废', () {
    test('同一分组又测了一次：还在路上的节点不发第二个请求，结果归新一轮；只有新一轮领剩下的节点', () async {
      final t = _Rig([_group('proxy', nodes)]);
      addTearDown(t.cubit.close);
      t.test('proxy');
      await pumpEventQueue();
      t.test('proxy');
      await pumpEventQueue();
      expect(t.asked, nodes.take(10), reason: '同一个节点同时测两次，后回来的失败会删掉先回来的延迟');
      t.reply('node-0', const NodeDelayFailed());
      t.reply('node-1', const NodeDelayOk(80));
      await pumpEventQueue();
      expect(t.failed('node-0'), isTrue, reason: '新一轮没有拿到在途请求的结果');
      expect(t.asked, nodes, reason: '第 11 个节点只由新一轮测一次');
      t.finishPending();
      await pumpEventQueue();
      expect(t.urlTests, hasLength(1), reason: '作废的一轮也退回了整组测速');
      expect(t.fallbacks, 1);
    });

    test('共用在途请求时，记录时间也用那个请求发起时的：期间推来的新记录仍算测通', () async {
      ClientGroup withRecord(int time) => ClientGroup(
        tag: 'g',
        type: 'selector',
        selectable: true,
        selected: 'node-a',
        isExpand: false,
        items: [ClientGroupItem(tag: 'node-a', type: 'shadowsocks', urlTestTime: time, urlTestDelay: 80)],
      );
      final t = _Rig([withRecord(100)]);
      addTearDown(t.cubit.close);
      t.test('g');
      await pumpEventQueue();
      t.vpn.push(VpnState(proxyState: const ProxyStarted(), groups: [withRecord(200)]));
      await pumpEventQueue();
      t.test('g');
      await pumpEventQueue();
      t.reply('node-a', const NodeDelayFailed());
      await pumpEventQueue();
      expect(t.verdicts.timedOut('g', urlTestTime: 200, node: 'node-a'), isFalse);
      expect(t.verdicts.timedOut('g', urlTestTime: 100, node: 'node-a'), isTrue);
    });

    test('上一次请求回来以后再测：重新发请求', () async {
      final t = _Rig([_group('proxy', ['node-a'])]);
      addTearDown(t.cubit.close);
      t.test('proxy');
      await pumpEventQueue();
      t.reply('node-a', const NodeDelayFailed());
      await pumpEventQueue();
      t.test('proxy');
      await pumpEventQueue();
      expect(t.asked, ['node-a', 'node-a']);
    });

    test('断开又连上以后再测：不共用上一条连接的在途请求', () async {
      final t = _Rig([_group('proxy', ['node-a'])]);
      addTearDown(t.cubit.close);
      t.test('proxy');
      await pumpEventQueue();
      t.vpn.push(t.vpn.state.copyWith(proxyState: const ProxyStopped()));
      await pumpEventQueue();
      t.vpn.push(VpnState(proxyState: const ProxyStarted(), groups: [_group('proxy', ['node-a'])]));
      await pumpEventQueue();
      t.test('proxy');
      await pumpEventQueue();
      expect(t.asked, ['node-a', 'node-a']);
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

  test('测速进行中：从发起到全部请求回来；两轮重叠时，都结束才算完', () async {
    final t = _Rig([_group('g', ['node-a']), _group('h', ['node-b'])]);
    addTearDown(t.cubit.close);
    expect(t.verdicts.testing, isFalse);
    t.test('g');
    expect(t.verdicts.testing, isTrue);
    t.test('h');
    await pumpEventQueue();
    t.reply('node-a', const NodeDelayOk(80));
    await pumpEventQueue();
    expect(t.verdicts.testing, isTrue);
    var ticks = 0;
    t.verdicts.tick.addListener(() => ticks++);
    t.reply('node-b', const NodeDelayOk(80));
    await pumpEventQueue();
    expect(t.verdicts.testing, isFalse);
    expect(ticks, 1, reason: '测完要通知界面重排');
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

  group('退回整组测速以后，结果一个一个回来', () {
    VpnState tested(Map<String, int> times) => VpnState(
      proxyState: const ProxyStarted(),
      groups: [
        ClientGroup(
          tag: 'proxy',
          type: 'selector',
          selectable: true,
          selected: 'node-a',
          isExpand: false,
          items: [
            for (final MapEntry(:key, :value) in times.entries)
              ClientGroupItem(tag: key, type: 'shadowsocks', urlTestTime: value, urlTestDelay: value == 0 ? 0 : 80),
          ],
        ),
      ],
    );

    Future<_Rig> fallback() async {
      final t = _Rig(const [])..vpn.push(tested({'node-a': 100, 'node-b': 0}));
      addTearDown(t.cubit.close);
      t.test('proxy');
      await pumpEventQueue();
      t.finishPending();
      await pumpEventQueue();
      expect(t.urlTests, hasLength(1));
      return t;
    }

    test('全部回来之前算在测：节点列表不重排', () async {
      final t = await fallback();
      expect(t.verdicts.testing, isTrue);
      t.vpn.push(tested({'node-a': 200, 'node-b': 0}));
      await pumpEventQueue();
      expect(t.verdicts.testing, isTrue, reason: '还有节点没有结果');
      t.vpn.push(tested({'node-a': 200, 'node-b': 201}));
      await pumpEventQueue();
      expect(t.verdicts.testing, isFalse);
    });

    test('测不通的节点：内核撤掉它的记录，也算回来了', () async {
      final t = await fallback();
      t.vpn.push(tested({'node-a': 0, 'node-b': 201}));
      await pumpEventQueue();
      expect(t.verdicts.testing, isFalse);
    });

    test('断开了：不再算在测', () async {
      final t = await fallback();
      t.vpn.push(const VpnState());
      await pumpEventQueue();
      expect(t.verdicts.testing, isFalse);
    });

    test('有节点一直没有结果：一段时间没有新结果以后不再算在测', () {
      fakeAsync((async) {
        late _Rig t;
        fallback().then((rig) => t = rig);
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 1));
        t.vpn.push(tested({'node-a': 200, 'node-b': 0}));
        async.elapse(const Duration(seconds: 15));
        expect(t.verdicts.testing, isTrue);
        async.elapse(const Duration(seconds: 2));
        expect(t.verdicts.testing, isFalse);
      });
    });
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
