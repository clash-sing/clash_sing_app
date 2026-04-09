import 'package:clash_sing_app/src/common/sing_box_providers.dart';
import 'package:clash_sing_app/src/data/api/ip_api.dart';
import 'package:clash_sing_app/src/vm/profile_detail_vm.dart';
import 'package:flutter/material.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_page_vm.g.dart';

class HomeState {
  HomeState({required this.proxyState, required this.profile});
  final ProxyState proxyState;
  final Profile? profile;

  HomeState copyWith({ProxyState? proxyState, Profile? profile}) =>
      HomeState(proxyState: proxyState ?? this.proxyState, profile: profile ?? this.profile);
}

@riverpod
class HomePageVM extends _$HomePageVM {
  @override
  HomeState build() {
    Future.delayed(Duration.zero, () {
      IpApi().getIpInfo().then((value) {
        debugPrint('ip == $value');
      });
    });
    final proxyState = ref.watch(proxyStateStreamProvider).value ?? ProxyState.stopped;

    debugPrint('proxyState == $proxyState');
    final profileState = ref.watch(profileDetailVMProvider);

    return HomeState(proxyState: proxyState, profile: profileState.profile);
  }
}