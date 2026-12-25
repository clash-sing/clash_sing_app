import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/tray_menu_model.dart';
import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart' show ProxyStarting;
import 'package:material_ui/material_ui.dart';

/// 把算好的菜单交给托盘的那个函数：测试里可以换。
@visibleForTesting
void Function(
  TrayMenuModel model, {
  required Future<void> Function(TrayPowerAction action) onPower,
  required Future<void> Function(String mode) onMode,
})
traySync = TrayService.instance.sync;

/// 让托盘菜单跟着连接状态走：连接阶段、出站模式、有没有订阅、界面语言变了，就把菜单换掉。
///
/// 菜单里点「连接」走的是和电源键同一条路（[requestConnect]，前置检查都在里面）。
/// 托盘没启用的平台（手机）上 [TrayService.sync] 什么都不做。
///
/// 直接听状态，不靠界面重建：macOS 上窗口收起以后没有帧，界面不重建，而菜单这时正要用。
class TrayBinding extends StatefulWidget {
  const TrayBinding({super.key, required this.child});

  final Widget child;

  @override
  State<TrayBinding> createState() => _TrayBindingState();
}

class _TrayBindingState extends State<TrayBinding> {
  late final List<StreamSubscription<Object?>> _subscriptions;

  /// 失败原因比连接状态晚一步到：它变了也要刷新一次提示文字。
  /// 鼠标操作的平台：连接请求被接受、前置检查还在走的那一段也算连接中，它变了也要换菜单。
  late final Listenable _notifiers = Listenable.merge([
    DesktopLog.failureReason,
    if (isDesktopPlatform) connectPreparing,
  ]);

  @override
  void initState() {
    super.initState();
    _subscriptions = [
      context.read<VpnBloc>().stream.listen((_) => _sync()),
      context.read<ProfileCubit>().stream.listen((_) => _sync()),
    ];
    _notifiers.addListener(_sync);
  }

  /// 界面语言变了也走这里（[_sync] 里用了 [S.of]）。
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void dispose() {
    _notifiers.removeListener(_sync);
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  void _sync() {
    final vpn = context.read<VpnBloc>().state;
    final hasSubscription = powerOperable(
      profileId: context.read<ProfileCubit>().state.profileId,
      state: vpn.proxyState,
    );
    final phase = hasSubscription
        ? withPreparing(connectionPhaseOf(vpn.proxyState, hasError: vpn.failure != null))
        : ConnectionPhase.idle;
    traySync(
      trayMenuModelOf(
        phase: phase,
        hasSubscription: hasSubscription,
        clashMode: vpn.clashMode,
        l10n: S.of(context),
        // 没连上时把原因的类别写进提示文字：窗口收着的时候提示条看不到
        failure: vpn.failure,
        failureReason: DesktopLog.failureReason.value,
      ),
      onPower: (action) async {
        if (!context.mounted) return;
        switch (action) {
          case TrayPowerAction.connect:
            // 窗口可能收在托盘里：前置检查要弹对话框时先把窗口叫出来
            await requestConnect(context, beforePrompt: TrayService.instance.showWindow);
          case TrayPowerAction.disconnect:
            // 连接中点的是「取消连接」（前置检查还在走、内核还停着的那一段也是）
            if (connectPreparing.value || context.read<VpnBloc>().state.proxyState is ProxyStarting) {
              requestCancelConnect(context);
            } else {
              requestDisconnect(context);
            }
        }
      },
      onMode: (mode) async {
        if (context.mounted) context.read<VpnBloc>().add(VpnClashModeChanged(mode));
      },
    );
  }
}
