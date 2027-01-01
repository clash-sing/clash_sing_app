import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/group/group_cubit.dart';
import 'package:clash_sing_app/src/blocs/profile/profile_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_log.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
import 'package:clash_sing_app/src/desktop/stopped_notice.dart';
import 'package:clash_sing_app/src/desktop/tray_menu_model.dart';
import 'package:clash_sing_app/src/desktop/tray_service.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_connect.dart';
import 'package:clash_sing_app/src/ui/main/destop/main_page_desktop.dart' show desktopProxiesRequest;
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/utils/next_node.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart' show ProxyStarting;
import 'package:material_ui/material_ui.dart';

/// 把算好的菜单交给托盘的那个函数：测试里可以换。
@visibleForTesting
void Function(
  TrayMenuModel model, {
  required Future<void> Function(TrayPowerAction action) onPower,
  required Future<void> Function(String mode) onMode,
  required Future<void> Function() onNode,
})
traySync = TrayService.instance.sync;

/// 主窗口现在看得见：没有收进托盘，也没有最小化。
bool windowOnScreen() => DesktopWindow.instance.isVisible && !DesktopWindow.instance.isMinimized;

/// 见 [windowOnScreen]：测试里可以换。
bool Function() trayWindowVisible = windowOnScreen;

/// 让托盘菜单跟着连接状态走：连接阶段、出站模式、有没有订阅、界面语言变了，就把菜单换掉。
/// Windows 上另有「下一个节点 / 选节点」，还跟着正在用的节点走；上次没连上时多一行「连接失败」。
///
/// 菜单里点「连接」走的是和电源键同一条路（[requestConnect]，前置检查都在里面）。
/// 托盘没启用的平台（手机）上 [TrayService.sync] 什么都不做。
///
/// 直接听状态，不靠界面重建：macOS 和 Windows 上窗口收起以后没有帧，界面不重建，而菜单这时正要用。
class TrayBinding extends StatefulWidget {
  const TrayBinding({super.key, required this.child});

  final Widget child;

  @override
  State<TrayBinding> createState() => _TrayBindingState();
}

class _TrayBindingState extends State<TrayBinding> {
  late final List<StreamSubscription<Object?>> _subscriptions;

  /// 菜单里有没有换节点这一项。
  final bool _switchesNode = defaultTargetPlatform == TargetPlatform.windows;

  /// 意外停下时的系统通知：只有 Windows 有。
  final StoppedNotice? _stoppedNotice = defaultTargetPlatform == TargetPlatform.windows ? StoppedNotice() : null;

  /// 从托盘点了「下一个节点」、内核还没换过去：从哪个节点换到哪个。
  ({String from, String to})? _switching;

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
      context.read<VpnBloc>().stream.listen(_onVpn),
      context.read<ProfileCubit>().stream.listen((_) => _sync()),
      if (_switchesNode) context.read<GroupCubit>().stream.listen(_onGroups),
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
    _stoppedNotice?.dispose();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;

  void _onVpn(VpnState vpn) {
    _sync();
    _stoppedNotice?.onState(vpn, S.of(context));
  }

  void _onGroups(GroupState state) {
    _sync();
    final switching = _switching;
    final selected = state.groups.firstOrNull?.selected;
    if (switching == null || selected == switching.from) return;
    _switching = null;
    // 窗口收着时提示条没人看到，托盘图标的提示文字里有节点名
    if (selected == switching.to && trayWindowVisible()) {
      SnackBarUtil.show(S.of(context).switchedToNode(displayNodeName(switching.to)));
    }
  }

  /// 点了「下一个节点 / 选节点」。能不能换按点的这一刻算：菜单开着的时候状态可能变过。
  Future<void> _onNode() async {
    if (!mounted) return;
    final groups = context.read<GroupCubit>();
    final group = groups.state.groups.firstOrNull;
    final next = nextNodeOf(group, clashMode: context.read<VpnBloc>().state.clashMode?.currentMode);
    if (group == null || next == null) {
      await TrayService.instance.showWindow();
      desktopProxiesRequest.value++;
      return;
    }
    _switching = (from: group.selected, to: next);
    groups.selectOutbound(group.tag, next);
  }

  TrayNode? _node(VpnState vpn) {
    if (!_switchesNode) return null;
    final groups = context.read<GroupCubit>().state.groups;
    return TrayNode(
      current: groups.lastOrNull?.selected ?? '',
      canSwitch: nextNodeOf(groups.firstOrNull, clashMode: vpn.clashMode?.currentMode) != null,
    );
  }

  void _sync() {
    final vpn = context.read<VpnBloc>().state;
    final hasSubscription = powerOperable(
      profileId: context.read<ProfileCubit>().state.profileId,
      state: vpn.proxyState,
    );
    final phase = hasSubscription
        ? withPreparing(connectionPhaseOf(vpn.proxyState, hasError: vpn.failure != null))
        : ConnectionPhase.idle;
    final model = trayMenuModelOf(
      phase: phase,
      hasSubscription: hasSubscription,
      clashMode: vpn.clashMode,
      l10n: S.of(context),
      // 没连上时把原因的类别写进提示文字：窗口收着的时候提示条看不到
      failure: vpn.failure,
      failureReason: DesktopLog.failureReason.value,
      node: _node(vpn),
    );
    // Mac 屏幕顶部菜单里的那一项写同一个词。没有订阅时也能点：那里会打开添加订阅
    unawaited(
      MacDesktopChannel.instance.setMenuPower(model.powerLabel, enabled: phase != ConnectionPhase.disconnecting),
    );
    traySync(
      model,
      onNode: _onNode,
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
