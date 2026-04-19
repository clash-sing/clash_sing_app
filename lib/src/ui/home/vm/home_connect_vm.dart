import 'package:clash_sing_app/src/data/api/ip_api.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'home_connect_vm.g.dart';

@riverpod
class HomeConnectVM extends _$HomeConnectVM {
  @override
  Future<IpModel?> build() async {
    try {
      final ipModel = await IpApi().getIpInfo();
      return ipModel;
    } catch (e, stackTrace) {
      throw AsyncValue.error(e, stackTrace);
    }
  }

  void refresh() async {
    try {
      state = const AsyncValue.loading();
      final ipModel = await IpApi().getIpInfo();
      state = AsyncValue.data(ipModel);
    } catch (e, stackTrace) {
      state = AsyncValue.error(e, stackTrace);
    }
  }
}
