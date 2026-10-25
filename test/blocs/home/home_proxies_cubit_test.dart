import 'dart:async';
import 'dart:convert';

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/home/home_proxies_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/subscription_item/subscription_item_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/noop_flutter_sing_box.dart';

class _FakeVpnBloc extends VpnBloc {
  _FakeVpnBloc() : super(singBox: NoopFlutterSingBox());

  final _controller = StreamController<VpnState>.broadcast();
  VpnState _state = const VpnState();

  @override
  VpnState get state => _state;

  @override
  Stream<VpnState> get stream => _controller.stream;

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
  _FakeGroupCubit([this._state = const GroupState()])
    : super(
        vpnBloc: _FakeVpnBloc(),
        profileCubit: _FakeProfileCubit(const ProfileState()),
        subscriptionItemCubit: _FakeSubscriptionItemCubit(),
      );

  final GroupState _state;
  final List<(String, String)> selections = [];

  @override
  GroupState get state => _state;

  @override
  void selectOutbound(String groupTag, String outboundTag) {
    selections.add((groupTag, outboundTag));
  }
}

void main() {
  HomeProxiesCubit create({
    VpnState vpnState = const VpnState(),
    ProfileState profileState = const ProfileState(profileId: 1),
    _FakeGroupCubit? group,
    _FakeSubscriptionItemCubit? subscriptionItem,
  }) {
    final cubit = HomeProxiesCubit(
      vpnBloc: _FakeVpnBloc()..push(vpnState),
      profileCubit: _FakeProfileCubit(profileState),
      subscriptionItemCubit: subscriptionItem ?? _FakeSubscriptionItemCubit(),
      groupCubit: group ?? _FakeGroupCubit(),
    );
    addTearDown(cubit.close);
    return cubit;
  }

  test('未启动时为空状态', () {
    final cubit = create();
    expect(cubit.state.outboundGroups, isEmpty);
    expect(cubit.state.allOutbounds, isEmpty);
  });

  test('启动但无订阅缓存时为空状态', () {
    final cubit = create(
      vpnState: const VpnState(proxyState: ProxyStarted()),
    );
    expect(cubit.state.outboundGroups, isEmpty);
  });

  test('从订阅配置与组状态派生选中节点与可选节点', () {
    final group = _FakeGroupCubit(
      GroupState(
        groups: [
          ClientGroup(
            tag: 'proxy',
            type: OutboundType.selector,
            selectable: true,
            selected: 'node-a',
            isExpand: false,
            items: [
              ClientGroupItem(
                tag: 'node-a',
                type: OutboundType.socks,
                urlTestTime: 0,
                urlTestDelay: 0,
              ),
            ],
          ),
        ],
        defaultGroup: 'proxy',
      ),
    );
    final subscriptionItem = _FakeSubscriptionItemCubit(
      SubscriptionItemsState(
        items: {
          1: SubscriptionItemEntry(
            singBox: _fixtureSingBox(),
            syncStatus: SyncStatus.success,
          ),
        },
      ),
    );
    final cubit = create(
      vpnState: VpnState(
        proxyState: const ProxyStarted(),
        clashMode: ClientClashMode(
          modes: const ['rule', 'global'],
          currentMode: 'Rule',
        ),
      ),
      group: group,
      subscriptionItem: subscriptionItem,
    );

    expect(cubit.state.selectedGroupItem?.tag, 'node-a');
    expect(cubit.state.defaultGroup, 'proxy');
    expect(
      cubit.state.allOutbounds.map((o) => o.tag),
      containsAll(['node-a', 'node-b']),
    );
  });

  test('changeOutbound 无默认组时不触发选择', () {
    final group = _FakeGroupCubit();
    final cubit = create(group: group);

    cubit.changeOutbound('node');

    expect(group.selections, isEmpty);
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
