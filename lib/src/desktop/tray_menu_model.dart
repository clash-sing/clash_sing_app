import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 托盘菜单里「连接 / 断开」那一项点了做什么。
enum TrayPowerAction { connect, disconnect }

/// 托盘菜单里的一项出站模式。
@immutable
class TrayModeItem {
  const TrayModeItem({required this.mode, required this.label, required this.checked});

  /// 内核认的名字（发给内核的就是它）。
  final String mode;

  /// 写在菜单上的名字。
  final String label;
  final bool checked;

  @override
  bool operator ==(Object other) =>
      other is TrayModeItem && other.mode == mode && other.label == label && other.checked == checked;

  @override
  int get hashCode => Object.hash(mode, label, checked);
}

/// 托盘菜单里随连接状态变的那几项。显示窗口、退出两项是固定的，不在这里。
@immutable
class TrayMenuModel {
  const TrayMenuModel({
    required this.powerLabel,
    required this.powerEnabled,
    required this.powerAction,
    required this.modes,
    required this.tooltip,
  });

  final String powerLabel;
  final bool powerEnabled;
  final TrayPowerAction powerAction;

  /// 出站模式。只在连着时有。
  final List<TrayModeItem> modes;

  /// 鼠标停在托盘图标上显示的文字：应用名、连没连上、什么模式。窗口收起以后，
  /// 这是不开菜单就能看到状态的唯一地方。
  final String tooltip;

  @override
  bool operator ==(Object other) =>
      other is TrayMenuModel &&
      other.powerLabel == powerLabel &&
      other.powerEnabled == powerEnabled &&
      other.powerAction == powerAction &&
      other.tooltip == tooltip &&
      listEquals(other.modes, modes);

  @override
  int get hashCode => Object.hash(powerLabel, powerEnabled, powerAction, tooltip, Object.hashAll(modes));
}

/// 按连接阶段算托盘菜单。
///
/// 连接中那一项是「取消连接」；断开中那一项写正在做什么，不能点；没有订阅时「连接」是灰的（托盘里没法去
/// 添加订阅，要回到窗口里）。出站模式只在连着时给。
TrayMenuModel trayMenuModelOf({
  required ConnectionPhase phase,
  required bool hasSubscription,
  required ClientClashMode? clashMode,
  required S l10n,
  VpnErrorKind? failure,
  String? failureReason,
}) {
  final (label, enabled, action) = switch (phase) {
    ConnectionPhase.connected => (l10n.actionDisconnect, true, TrayPowerAction.disconnect),
    // 连接中能取消：点了就停下这一次连接
    ConnectionPhase.connecting => (l10n.actionCancelConnect, true, TrayPowerAction.disconnect),
    ConnectionPhase.disconnecting => (l10n.a11yDisconnecting, false, TrayPowerAction.connect),
    ConnectionPhase.idle || ConnectionPhase.failed => (l10n.actionConnect, hasSubscription, TrayPowerAction.connect),
  };
  final modes = phase == ConnectionPhase.connected && clashMode != null
      ? [
          for (final mode in clashMode.modes)
            TrayModeItem(
              mode: mode,
              label: clashModeLabel(l10n, mode),
              // 内核给的当前模式和列表里的写法可能大小写不同（如 Rule / rule）
              checked: mode.toLowerCase() == clashMode.currentMode.toLowerCase(),
            ),
        ]
      : const <TrayModeItem>[];
  final word = switch (phase) {
    ConnectionPhase.idle => l10n.notConnected,
    ConnectionPhase.connecting => l10n.connecting,
    ConnectionPhase.connected => l10n.connected,
    ConnectionPhase.disconnecting => l10n.a11yDisconnecting,
    ConnectionPhase.failed => switch (failure) {
      VpnErrorKind.permissionDenied => l10n.connectFailNoPermission,
      VpnErrorKind.ruleSetDownload => l10n.connectFailRuleSet,
      VpnErrorKind.configMissing => l10n.connectFailNoConfig,
      // 系统对提示文字有长度上限（Windows 是 127 个字符）：原因只取开头一段
      _ => failureReason == null || failureReason.isEmpty
          ? l10n.connectFailed
          : l10n.connectFailedWith(failureReason.length > 80 ? '${failureReason.substring(0, 80)}…' : failureReason),
    },
  };
  final current = modes.where((m) => m.checked).firstOrNull;
  return TrayMenuModel(
    powerLabel: label,
    powerEnabled: enabled,
    powerAction: action,
    modes: modes,
    tooltip: [l10n.appTitle, word, ?current?.label].join(' · '),
  );
}
