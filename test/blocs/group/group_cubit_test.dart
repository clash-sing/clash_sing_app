import 'dart:async';

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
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
}
