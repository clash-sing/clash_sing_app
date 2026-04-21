import 'package:clash_sing_app/src/vm/profile_detail_vm.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'proxies_vm.g.dart';

class ProxiesState {
  ProxiesState({this.singBox});
  final SingBox? singBox;
}

@riverpod
class ProxiesViewModel extends _$ProxiesViewModel {
  @override
  ProxiesState build() {
    final profileDetail = ref.watch(profileDetailVMProvider);
    final singBox = profileDetail.singBox;
    
    return ProxiesState(singBox: singBox);
  }
}
