import 'dart:async';

import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/proxies/proxies_cubit.dart';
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
  @override
  Future<void> ensureLoaded(int profileId) async {}
}

class _FakeGroupCubit extends GroupCubit {
  _FakeGroupCubit()
    : super(
        vpnBloc: _FakeVpnBloc(),
        profileCubit: _FakeProfileCubit(const ProfileState()),
        subscriptionItemCubit: _FakeSubscriptionItemCubit(),
      );

  @override
  GroupState get state => const GroupState();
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
}
