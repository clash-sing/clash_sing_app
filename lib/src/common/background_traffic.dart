import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:flutter/widgets.dart';

/// 安卓：界面看不见时不接收流量状态，省电。内核每秒推送一次，界面看不见（包括关屏）时也推；
/// 看得见后接着收。VPN 在单独的进程里，不受影响。
class BackgroundTraffic with WidgetsBindingObserver {
  BackgroundTraffic(this._vpnBloc);

  final VpnBloc _vpnBloc;

  /// App 运行期间一直有效，不需要停止。
  void start() {
    WidgetsBinding.instance.addObserver(this);
    // 注册观察者以前的变化不会再通知
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null) didChangeAppLifecycleState(state);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _vpnBloc.add(const VpnTrafficWatchChanged(false));
    } else if (state == AppLifecycleState.resumed || state == AppLifecycleState.inactive) {
      // inactive 时界面看得见。分屏时焦点在另一个窗口，从后台重新显示只到 inactive，不会有 resumed
      _vpnBloc.add(const VpnTrafficWatchChanged(true));
    }
  }
}
