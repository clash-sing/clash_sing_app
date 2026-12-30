import 'package:clash_sing_app/src/ui/home/mobile/clash_mode_switch.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show StringCharacters;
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

/// 现在用的节点，和能不能直接换成下一个（见 `nextNodeOf`）。
@immutable
class TrayNode {
  const TrayNode({required this.current, required this.canSwitch});

  final String current;
  final bool canSwitch;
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
    required this.connected,
    this.failed,
    this.nodeLabel,
    this.currentNode,
  });

  final String powerLabel;
  final bool powerEnabled;
  final TrayPowerAction powerAction;

  /// 上次没连上时，「连接」上面写「连接失败」，不能点：不写的话，点完再打开菜单和没点过一样。
  /// 原因在提示文字和窗口里。只在 Windows 上有，别的平台是 null。
  final String? failed;

  /// 出站模式。只在连着时有。
  final List<TrayModeItem> modes;

  /// 换节点那一项写什么：能直接换时是「下一个节点」，不能时是「选节点」。null 是没有这一项。
  final String? nodeLabel;

  /// 换节点那一项上面写「当前使用 …」，不能点：换完再打开菜单就能确认。只在能直接换时有。
  /// 用自动选择时不写：节点会自己变，菜单要跟着重建，提示文字里有。
  final String? currentNode;

  /// 鼠标停在托盘图标上显示的文字：应用名、连没连上、什么模式、哪个节点。窗口收起以后，
  /// 这是不开菜单就能看到状态的唯一地方。
  final String tooltip;

  /// 连上了没有：托盘图标用哪一张（见 `TrayService.windowsIconFor`）。
  final bool connected;

  /// 菜单里的几项都一样，最多只有提示文字和图标不同。
  bool sameMenu(TrayMenuModel other) =>
      other.powerLabel == powerLabel &&
      other.powerEnabled == powerEnabled &&
      other.powerAction == powerAction &&
      other.failed == failed &&
      other.nodeLabel == nodeLabel &&
      other.currentNode == currentNode &&
      listEquals(other.modes, modes);

  @override
  bool operator ==(Object other) =>
      other is TrayMenuModel && other.tooltip == tooltip && other.connected == connected && sameMenu(other);

  @override
  int get hashCode =>
      Object.hash(powerLabel, powerEnabled, powerAction, failed, nodeLabel, currentNode, tooltip, connected, Object.hashAll(modes));
}

/// 按连接阶段算托盘菜单。
///
/// 连接中那一项是「取消连接」；断开中那一项写正在做什么，不能点；没有订阅时「连接」是灰的（托盘里没法去
/// 添加订阅，要回到窗口里）。出站模式和换节点只在连着时给；[node] 为空时没有换节点这一项。
TrayMenuModel trayMenuModelOf({
  required ConnectionPhase phase,
  required bool hasSubscription,
  required ClientClashMode? clashMode,
  required S l10n,
  VpnErrorKind? failure,
  String? failureReason,
  TrayNode? node,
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
  final direct = isDirectMode(clashMode?.currentMode);
  final word = switch (phase) {
    ConnectionPhase.idle => l10n.notConnected,
    ConnectionPhase.connecting => l10n.connecting,
    // 直连时流量不走代理，不写「已连接」；后面也不再写一遍出站模式
    ConnectionPhase.connected => direct ? l10n.connectedDirect : l10n.connected,
    ConnectionPhase.disconnecting => l10n.a11yDisconnecting,
    ConnectionPhase.failed => switch (failure) {
      VpnErrorKind.permissionDenied => l10n.connectFailNoPermission,
      VpnErrorKind.ruleSetDownload => l10n.connectFailRuleSet,
      VpnErrorKind.configMissing => l10n.connectFailNoConfig,
      VpnErrorKind.serviceNotRunning => l10n.connectFailNoService,
      VpnErrorKind.kernelFiles => l10n.connectFailKernelFiles,
      // 系统对提示文字有长度上限（Windows 是 127 个字符）：原因只取开头一段
      _ => failureReason == null || failureReason.isEmpty
          ? l10n.connectFailed
          : VpnErrorText.sentenceOf(l10n, failureReason) ??
                l10n.connectFailedWith(failureReason.length > 80 ? '${failureReason.substring(0, 80)}…' : failureReason),
    },
  };
  final current = modes.where((m) => m.checked).firstOrNull;
  final tooltip = [l10n.appTitle, word, if (!direct) ?current?.label].join(' · ');
  final connectedNode = phase == ConnectionPhase.connected ? node : null;
  return TrayMenuModel(
    powerLabel: label,
    powerEnabled: enabled,
    powerAction: action,
    modes: modes,
    connected: phase == ConnectionPhase.connected,
    failed: phase == ConnectionPhase.failed && defaultTargetPlatform == TargetPlatform.windows ? l10n.connectFailed : null,
    nodeLabel: connectedNode == null || direct
        ? null
        : connectedNode.canSwitch
        ? l10n.trayNextNode
        : l10n.trayChooseNode,
    // Windows 菜单里单个 & 是快捷键标记，写两个才显示出来
    currentNode: connectedNode == null || !connectedNode.canSwitch
        ? null
        : l10n.a11yVia(_shorten(displayNodeName(connectedNode.current), 40).replaceAll('&', '&&')),
    // 直连模式不经过节点，不写节点名
    tooltip: connectedNode == null || direct ? tooltip : _withNode(tooltip, displayNodeName(connectedNode.current)),
  );
}

/// 提示文字后面加上节点名。系统对提示文字有长度上限（Windows 是 127 个字符），放不下就截短。
String _withNode(String tooltip, String node) =>
    node.isEmpty ? tooltip : '$tooltip · ${_shorten(node, 123 - tooltip.length)}';

/// 超过 [max] 个字符就截短，末尾加省略号；表情不会从中间切开。
String _shorten(String text, int max) {
  if (text.length <= max) return text;
  final out = StringBuffer();
  for (final char in text.characters) {
    if (out.length + char.length > max - 1) break;
    out.write(char);
  }
  return '$out…';
}
