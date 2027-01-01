import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// 连接阶段读给读屏的说法。「断开中」不用画面上的「断开连接」：那听起来像一颗按钮的名字。
/// [direct]：连着、出站模式是直连，流量不走代理，不说「已连接」。
String phaseSpoken(S l10n, ConnectionPhase phase, {bool direct = false}) => switch (phase) {
  ConnectionPhase.idle => l10n.notConnected,
  ConnectionPhase.connecting => l10n.connecting,
  ConnectionPhase.connected => direct ? l10n.connectedDirect : l10n.connected,
  ConnectionPhase.disconnecting => l10n.a11yDisconnecting,
  ConnectionPhase.failed => l10n.connectFailed,
};

/// 连接阶段变了就给读屏播报一次；连着时换成直连、再换回来也播报。
///
/// 包在主框架外面：电源键在每一页都有，在节点页、订阅页、设置页按它，
/// 也要听得到「连接中」「已连接」。主页页头的状态词只有停在主页时读得到。
class PhaseAnnouncer extends StatefulWidget {
  const PhaseAnnouncer({super.key, required this.phase, this.direct = false, required this.child});

  final ConnectionPhase phase;

  /// 出站模式是直连（见 [phaseSpoken]）。
  final bool direct;
  final Widget child;

  @override
  State<PhaseAnnouncer> createState() => _PhaseAnnouncerState();
}

class _PhaseAnnouncerState extends State<PhaseAnnouncer> {
  @override
  void didUpdateWidget(PhaseAnnouncer old) {
    super.didUpdateWidget(old);
    final l10n = S.of(context);
    final now = phaseSpoken(l10n, widget.phase, direct: widget.direct);
    if (old.phase == widget.phase && phaseSpoken(l10n, old.phase, direct: old.direct) == now) return;
    SemanticsService.sendAnnouncement(
      View.of(context),
      now,
      Directionality.of(context),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
