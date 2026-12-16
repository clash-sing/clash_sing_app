import 'dart:async';
import 'dart:convert';

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
  _FakeSubscriptionItemCubit([this._state]);

  final SubscriptionItemsState? _state;

  @override
  SubscriptionItemsState get state => _state ?? super.state;

  @override
  Future<void> ensureLoaded(int profileId) async {}
}

class _FakeGroupCubit extends GroupCubit {
  _FakeGroupCubit([this._groups = const []])
    : super(
        vpnBloc: _FakeVpnBloc(),
        profileCubit: _FakeProfileCubit(const ProfileState()),
        subscriptionItemCubit: _FakeSubscriptionItemCubit(),
      );

  final List<ClientGroup> _groups;

  @override
  GroupState get state => GroupState(groups: _groups);

  /// 转来的测速请求：分组和 onFallback。
  final tested = <({String? groupTag, void Function()? onFallback})>[];

  @override
  void testGroup({String? groupTag, void Function()? onFallback}) =>
      tested.add((groupTag: groupTag, onFallback: onFallback));
}

void main() {
  ProxiesCubit create({
    _FakeVpnBloc? vpn,
    ProfileState profileState = const ProfileState(profileId: 1),
  }) {
    final cubit = ProxiesCubit(
      vpnBloc: vpn ?? _FakeVpnBloc(),
      profileCubit: _FakeProfileCubit(profileState),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(),
      groupCubit: _FakeGroupCubit(),
    );
    addTearDown(cubit.close);
    return cubit;
  }

  test('无选中订阅时为空状态', () {
    final cubit = create(profileState: const ProfileState());
    expect(cubit.state.groups, isEmpty);
    expect(cubit.state.groupItems, isEmpty);
  });

  test('运行中 selectProxy 转发 VpnOutboundChanged', () {
    final vpn = _FakeVpnBloc()..push(const VpnState(proxyState: ProxyStarted()));
    final cubit = create(vpn: vpn);

    cubit.selectProxy(groupTag: 'proxy', outboundTag: 'node');

    expect(vpn.events.single, isA<VpnOutboundChanged>());
  });

  test('运行中 setGroupExpand 转发 VpnGroupExpandChanged', () {
    final vpn = _FakeVpnBloc()..push(const VpnState(proxyState: ProxyStarted()));
    final cubit = create(vpn: vpn);

    cubit.setGroupExpand(groupTag: 'proxy', isExpanded: true);

    expect(vpn.events.single, isA<VpnGroupExpandChanged>());
  });

  test('换订阅的那一刻内核报的还是上一个订阅的分组：同名分组的类型以配置为准，选中项不是这一组的成员就不认', () {
    // ProfileCubit 先发布新订阅的 id，再合并配置、请求重载；这中间内核报的分组还是旧的。
    // 分组常常同名：旧订阅的 other 是自动选择、选中 node-x，新订阅的 other 是手动选择、成员只有 a、b
    final items = SubscriptionItemsState(
      items: {
        1: SubscriptionItemEntry(singBox: _threeGroupSingBox(), syncStatus: SyncStatus.success),
      },
    );
    final vpn = _FakeVpnBloc()
      ..push(
        VpnState(
          proxyState: const ProxyStarted(),
          groups: [
            ClientGroup(
              tag: 'other',
              type: OutboundType.urltest,
              selectable: false,
              selected: 'node-x',
              isExpand: false,
              items: const [],
            ),
          ],
        ),
      );
    final cubit = ProxiesCubit(
      vpnBloc: vpn,
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(items),
      groupCubit: _FakeGroupCubit(),
    );
    addTearDown(cubit.close);

    final other = cubit.state.groups.firstWhere((g) => g.tag == 'other');
    expect(other.type, OutboundType.selector);
    expect(other.selectable, isTrue);
    expect(other.selected, '');
  });

  group('换订阅的那一刻内核报的还是上一个订阅的分组（先发布新订阅 id，再合并配置、重载内核）', () {
    SubscriptionItemsState items() => SubscriptionItemsState(
      items: {1: SubscriptionItemEntry(singBox: _threeGroupSingBox(), syncStatus: SyncStatus.success)},
    );

    // 旧订阅的 proxy：选中 node-x，成员是 node-x 和 node-b；node-b 在新订阅里也有
    ClientGroup staleProxy() => ClientGroup(
      tag: 'proxy',
      type: OutboundType.urltest,
      selectable: false,
      selected: 'node-x',
      isExpand: true,
      items: [
        ClientGroupItem(tag: 'node-x', type: 'socks', urlTestTime: 5, urlTestDelay: 500),
        ClientGroupItem(tag: 'node-b', type: 'socks', urlTestTime: 6, urlTestDelay: 600),
      ],
    );

    test('选中链路上的同名分组对不上当前配置：整组不认（类型、选中项、延迟都不带过来）', () {
      final cubit = ProxiesCubit(
        vpnBloc: _FakeVpnBloc()..push(VpnState(proxyState: const ProxyStarted(), groups: [staleProxy()])),
        profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
        subscriptionItemCubit: _FakeSubscriptionItemCubit(items()),
        groupCubit: _FakeGroupCubit([staleProxy()]),
      );
      addTearDown(cubit.close);

      final proxy = cubit.state.groups.firstWhere((g) => g.tag == 'proxy');
      expect(proxy.type, OutboundType.selector);
      expect(proxy.selectable, isTrue);
      expect(proxy.selected, '');
      // node-b 在新订阅里也有，但这份延迟是旧分组测的：不写
      expect(cubit.state.groupItems.firstWhere((i) => i.tag == 'node-b').urlTestDelay, 0);
    });

    test('选中项是成员、但报的成员里有一个不在当前配置的这一组里：两个来源都整组不认', () {
      // node-c 在这个订阅里有，但只属于 other 组，不属于 proxy 组：核对的是「这一组的成员」，
      // 不是「这个订阅里有没有这个节点」
      SubscriptionItemsState withC() => SubscriptionItemsState(
        items: {1: SubscriptionItemEntry(singBox: _groupsWithExtraNode(), syncStatus: SyncStatus.success)},
      );
      ClientGroup stale() => ClientGroup(
        tag: 'proxy',
        type: OutboundType.selector,
        selectable: true,
        selected: 'node-b',
        isExpand: true,
        items: [
          ClientGroupItem(tag: 'node-b', type: 'socks', urlTestTime: 6, urlTestDelay: 600),
          ClientGroupItem(tag: 'node-c', type: 'socks', urlTestTime: 5, urlTestDelay: 500),
        ],
      );
      for (final fromChain in [false, true]) {
        final cubit = ProxiesCubit(
          vpnBloc: _FakeVpnBloc()..push(VpnState(proxyState: const ProxyStarted(), groups: fromChain ? const [] : [stale()])),
          profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
          subscriptionItemCubit: _FakeSubscriptionItemCubit(withC()),
          groupCubit: _FakeGroupCubit(fromChain ? [stale()] : const []),
        );
        addTearDown(cubit.close);
        final proxy = cubit.state.groups.firstWhere((g) => g.tag == 'proxy');
        expect(proxy.selected, '', reason: 'fromChain=$fromChain');
        expect(proxy.isExpand, isFalse, reason: 'fromChain=$fromChain');
        for (final tag in ['node-b', 'node-c']) {
          expect(cubit.state.groupItems.firstWhere((i) => i.tag == tag).urlTestDelay, 0, reason: 'fromChain=$fromChain $tag');
        }
      }
    });

    test('选中链路上的分组：报的成员都对得上，只有选中项不是这一组的成员，也整组不认', () {
      final stale = ClientGroup(
        tag: 'proxy',
        type: OutboundType.selector,
        selectable: true,
        selected: 'node-x',
        isExpand: true,
        items: [ClientGroupItem(tag: 'node-b', type: 'socks', urlTestTime: 6, urlTestDelay: 600)],
      );
      final cubit = ProxiesCubit(
        vpnBloc: _FakeVpnBloc()..push(const VpnState(proxyState: ProxyStarted())),
        profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
        subscriptionItemCubit: _FakeSubscriptionItemCubit(items()),
        groupCubit: _FakeGroupCubit([stale]),
      );
      addTearDown(cubit.close);

      final proxy = cubit.state.groups.firstWhere((g) => g.tag == 'proxy');
      expect(proxy.selected, '');
      expect(proxy.isExpand, isFalse);
      expect(cubit.state.groupItems.firstWhere((i) => i.tag == 'node-b').urlTestDelay, 0);
    });

    test('类型和能不能选一律以当前配置为准：选中链路上对得上的分组也不改它们（内核报成别的类型时）', () {
      // 成员、选中项都对得上，只有类型是旧订阅的（旧的是自动选择，新的是手动选择）
      final sameMembersOldType = ClientGroup(
        tag: 'proxy',
        type: OutboundType.urltest,
        selectable: false,
        selected: 'node-b',
        isExpand: true,
        items: [ClientGroupItem(tag: 'node-b', type: 'socks', urlTestTime: 2, urlTestDelay: 60)],
      );
      final cubit = ProxiesCubit(
        vpnBloc: _FakeVpnBloc()..push(VpnState(proxyState: const ProxyStarted(), groups: [sameMembersOldType])),
        profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
        subscriptionItemCubit: _FakeSubscriptionItemCubit(items()),
        groupCubit: _FakeGroupCubit([sameMembersOldType]),
      );
      addTearDown(cubit.close);

      final proxy = cubit.state.groups.firstWhere((g) => g.tag == 'proxy');
      expect(proxy.type, OutboundType.selector);
      expect(proxy.selectable, isTrue);
      // 展开状态只有选中链路给，照常取
      expect(proxy.isExpand, isTrue);
    });

    test('内核报的分组和当前配置对得上（成员都在、选中项是成员）：照常认', () {
      final fresh = ClientGroup(
        tag: 'proxy',
        type: OutboundType.selector,
        selectable: true,
        selected: 'node-b',
        isExpand: true,
        items: [
          ClientGroupItem(tag: 'node-a', type: 'socks', urlTestTime: 1, urlTestDelay: 30),
          ClientGroupItem(tag: 'node-b', type: 'socks', urlTestTime: 2, urlTestDelay: 60),
        ],
      );
      final cubit = ProxiesCubit(
        vpnBloc: _FakeVpnBloc()..push(VpnState(proxyState: const ProxyStarted(), groups: [fresh])),
        profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
        subscriptionItemCubit: _FakeSubscriptionItemCubit(items()),
        groupCubit: _FakeGroupCubit([fresh]),
      );
      addTearDown(cubit.close);

      expect(cubit.state.groups.firstWhere((g) => g.tag == 'proxy').selected, 'node-b');
      expect(cubit.state.groupItems.firstWhere((i) => i.tag == 'node-b').urlTestDelay, 60);
    });
  });

  test('不在当前选中链路上的分组，也拿到内核报的选中项和延迟', () {
    // GroupCubit 只给「默认组 → 它选中的嵌套组 …」这一条链路。节点页要显示全部分组，
    // 所以别的分组（这里的 other、auto）要直接从内核报的分组里取，否则它们的选中项
    // 永远是空的：看不到当前用的是哪个，点了也没有任何变化
    final items = SubscriptionItemsState(
      items: {
        1: SubscriptionItemEntry(singBox: _threeGroupSingBox(), syncStatus: SyncStatus.success),
      },
    );
    final vpn = _FakeVpnBloc()
      ..push(
        VpnState(
          proxyState: const ProxyStarted(),
          groups: [
            ClientGroup(
              tag: 'proxy',
              type: OutboundType.selector,
              selectable: true,
              selected: 'node-a',
              isExpand: true,
              items: [ClientGroupItem(tag: 'node-a', type: 'socks', urlTestTime: 1, urlTestDelay: 30)],
            ),
            ClientGroup(
              tag: 'other',
              type: OutboundType.selector,
              selectable: true,
              selected: 'node-b',
              isExpand: false,
              items: [ClientGroupItem(tag: 'node-b', type: 'socks', urlTestTime: 2, urlTestDelay: 77)],
            ),
            ClientGroup(
              tag: 'auto',
              type: OutboundType.urltest,
              selectable: false,
              selected: 'node-a',
              isExpand: false,
              items: const [],
            ),
          ],
        ),
      );
    final cubit = ProxiesCubit(
      vpnBloc: vpn,
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(items),
      // 链路上一个组都没有（最不利的情况）
      groupCubit: _FakeGroupCubit(),
    );
    addTearDown(cubit.close);

    ClientGroup of(String tag) => cubit.state.groups.firstWhere((g) => g.tag == tag);
    expect(of('proxy').selected, 'node-a');
    expect(of('other').selected, 'node-b');
    expect(of('other').selectable, isTrue);
    expect(of('auto').selected, 'node-a');
    expect(of('auto').selectable, isFalse);
    expect(cubit.state.groupItems.firstWhere((i) => i.tag == 'node-b').urlTestDelay, 77);
  });

  test('没连接时：分组的选中项是空的（内核没在跑，没有东西可报）', () {
    final items = SubscriptionItemsState(
      items: {
        1: SubscriptionItemEntry(singBox: _threeGroupSingBox(), syncStatus: SyncStatus.success),
      },
    );
    final cubit = ProxiesCubit(
      vpnBloc: _FakeVpnBloc(),
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(items),
      groupCubit: _FakeGroupCubit(),
    );
    addTearDown(cubit.close);
    expect(cubit.state.groups.map((g) => g.selected).toSet(), {''});
  });

  testWidgets('没连接时点节点、测速：提示走翻译（英文界面出英文），不是写死的中文', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: scaffoldMessengerKey,
        locale: const Locale('en'),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: const Scaffold(body: SizedBox.expand()),
      ),
    );
    final cubit = create();
    final en = S.of(tester.element(find.byType(Scaffold)));

    cubit.selectProxy(groupTag: 'proxy', outboundTag: 'node');
    await tester.pump();
    expect(find.text(en.startProxyFirst), findsOneWidget);
    expect(find.text('请先启动代理服务'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 5));

    cubit.testGroup(groupTag: 'proxy');
    await tester.pump();
    expect(find.text(en.startProxyFirst), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  test('已连接时测速：把 onFallback 原样交给 GroupCubit', () {
    final vpn = _FakeVpnBloc()..push(const VpnState(proxyState: ProxyStarted()));
    final group = _FakeGroupCubit();
    final cubit = ProxiesCubit(
      vpnBloc: vpn,
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(),
      groupCubit: group,
    );
    addTearDown(cubit.close);
    addTearDown(group.close);
    var calls = 0;
    cubit.testGroup(groupTag: 'proxy', onFallback: () => calls++);
    expect(group.tested.single.groupTag, 'proxy');
    group.tested.single.onFallback!();
    expect(calls, 1);
  });

  test('从订阅配置派生组与节点集合', () {
    final items = SubscriptionItemsState(
      items: {
        1: SubscriptionItemEntry(
          singBox: _fixtureSingBox(),
          syncStatus: SyncStatus.success,
        ),
      },
    );
    final cubit = ProxiesCubit(
      vpnBloc: _FakeVpnBloc(),
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(items),
      groupCubit: _FakeGroupCubit(),
    );
    addTearDown(cubit.close);

    expect(cubit.state.groups, hasLength(1));
    expect(cubit.state.groups.single.tag, 'proxy');
    expect(
      cubit.state.groupItems.map((i) => i.tag),
      containsAll(['proxy', 'node-a', 'node-b']),
    );
  });

  test('分组成员里有直连出站时照常派生分组，不抛异常（直连不作为节点列出）', () {
    final items = SubscriptionItemsState(
      items: {
        1: SubscriptionItemEntry(
          singBox: SingBox.fromJson(
            jsonDecode('''
            {
              "dns": {},
              "inbounds": [],
              "outbounds": [
                {"type": "selector", "tag": "proxy", "outbounds": ["direct", "node-a"]},
                {"type": "direct", "tag": "direct"},
                {"type": "block", "tag": "node-a"}
              ],
              "route": {}
            }
            ''')
                as Map<String, dynamic>,
          ),
          syncStatus: SyncStatus.success,
        ),
      },
    );
    final cubit = ProxiesCubit(
      vpnBloc: _FakeVpnBloc(),
      profileCubit: _FakeProfileCubit(const ProfileState(profileId: 1)),
      subscriptionItemCubit: _FakeSubscriptionItemCubit(items),
      groupCubit: _FakeGroupCubit(),
    );
    addTearDown(cubit.close);

    expect(cubit.state.groups, hasLength(1));
    expect(cubit.state.groups.single.items!.map((i) => i.tag), ['node-a']);
  });
}

/// 最小 sing-box 配置：一个 selector 组 + 两个节点
SingBox _fixtureSingBox() => SingBox.fromJson(
  jsonDecode('''
  {
    "dns": {},
    "inbounds": [],
    "route": {},
    "outbounds": [
      {
        "type": "selector",
        "tag": "proxy",
        "outbounds": ["node-a", "node-b"],
        "default": "node-a"
      },
      {"type": "socks", "tag": "node-a", "server": "127.0.0.1", "server_port": 1},
      {"type": "socks", "tag": "node-b", "server": "127.0.0.1", "server_port": 2}
    ]
  }
  ''',
  ) as Map<String, dynamic>,
);

/// 两个分组、三个节点：proxy 组只有 a、b；other 组多一个 node-c（在订阅里，但不属于 proxy 组）。
SingBox _groupsWithExtraNode() => SingBox.fromJson(
  jsonDecode('''
  {
    "dns": {},
    "inbounds": [],
    "route": {},
    "outbounds": [
      {"type": "selector", "tag": "proxy", "outbounds": ["node-a", "node-b"], "default": "node-a"},
      {"type": "selector", "tag": "other", "outbounds": ["node-a", "node-c"]},
      {"type": "socks", "tag": "node-a", "server": "127.0.0.1", "server_port": 1},
      {"type": "socks", "tag": "node-b", "server": "127.0.0.1", "server_port": 2},
      {"type": "socks", "tag": "node-c", "server": "127.0.0.1", "server_port": 3}
    ]
  }
  '''),
);

/// 三个分组：proxy（手动选）、other（手动选）、auto（自动选），两个节点
SingBox _threeGroupSingBox() => SingBox.fromJson(
  jsonDecode('''
  {
    "dns": {},
    "inbounds": [],
    "route": {},
    "outbounds": [
      {"type": "selector", "tag": "proxy", "outbounds": ["node-a", "node-b"], "default": "node-a"},
      {"type": "selector", "tag": "other", "outbounds": ["node-a", "node-b"]},
      {"type": "urltest", "tag": "auto", "outbounds": ["node-a", "node-b"]},
      {"type": "socks", "tag": "node-a", "server": "127.0.0.1", "server_port": 1},
      {"type": "socks", "tag": "node-b", "server": "127.0.0.1", "server_port": 2}
    ]
  }
  '''),
);
