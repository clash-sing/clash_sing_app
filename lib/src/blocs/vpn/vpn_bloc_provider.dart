import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';

/// 把 [VpnBloc] 提供给界面。和 `BlocProvider` 的差别只有一处：只有流量状态
/// （[VpnState.clientStatus]）变了时，不通知用 `context.select` 取数的部件。
///
/// 内核每秒推一次流量状态。`BlocProvider` 每次都要一帧去问各个部件变没变，问完都没变，
/// 这一帧也已经画了；Windows 上画一帧就是把整个窗口重画一次。
///
/// 要显示流量状态的部件用 `BlocSelector` 或 `BlocListener`：它们直接听 [VpnBloc]，
/// 取出来的东西变了才重建。用 `context.select` 取 `clientStatus` 不会跟着更新。
class VpnBlocProvider extends InheritedProvider<VpnBloc> {
  VpnBlocProvider({super.key, required Create<VpnBloc> super.create, super.child})
    : super(dispose: (_, bloc) => bloc.close(), startListening: _startListening);

  VpnBlocProvider.value({super.key, required super.value, super.child}) : super.value(startListening: _startListening);

  static VoidCallback _startListening(InheritedContext<VpnBloc?> element, VpnBloc bloc) {
    var last = bloc.state;
    final sub = bloc.stream.listen((state) {
      final onlyStatus = state.sameExceptClientStatus(last);
      last = state;
      if (!onlyStatus) element.markNeedsNotifyDependents();
    });
    return sub.cancel;
  }
}
