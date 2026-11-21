import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';

import 'noop_flutter_sing_box.dart';

/// 只记下界面发来的请求、不去动内核的 VpnBloc 替身；状态由测试直接推。
class RecordingVpnBloc extends VpnBloc {
  RecordingVpnBloc() : super(singBox: NoopFlutterSingBox());

  /// 界面发过来的请求，按先后。
  final List<VpnEvent> events = [];

  @override
  void add(VpnEvent event) => events.add(event);

  // ignore: invalid_use_of_visible_for_testing_member
  void push(VpnState s) => emit(s);
}
