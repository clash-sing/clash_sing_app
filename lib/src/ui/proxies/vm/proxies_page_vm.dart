import 'package:clash_sing_app/src/vm/profile_detail_vm.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'proxies_page_vm.g.dart';

class ProxiesPageState {
  ProxiesPageState({this.singBox});
  final SingBox? singBox;
}

@riverpod
class ProxiesPageViewModel extends _$ProxiesPageViewModel {
  @override
  ProxiesPageState build() {
    final profileDetail = ref.watch(profileDetailVMProvider);
    final singBox = profileDetail.singBox;
    
    return ProxiesPageState(singBox: singBox);
  }
}
