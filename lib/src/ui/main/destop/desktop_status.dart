import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/readouts.dart';
import 'package:clash_sing_app/src/utils/node_name.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:material_ui/material_ui.dart';

/// 侧栏里电源键上面的读数。读数不带底色，直接写在侧栏上，不能点。
///
/// 连着时：当前节点、出站模式、上下行网速——在哪一页都看得到走的是哪里。
/// 上一次没连上时：写为什么（提示条几秒就没了，原因要留着），下面一行去看日志。
/// 别的时候什么都不写。
class DesktopStatus extends StatelessWidget {
  const DesktopStatus({
    super.key,
    this.node,
    this.mode,
    this.uplink,
    this.downlink,
    this.failure,
    this.onLogs,
  });

  /// 当前节点的名字。
  final String? node;

  /// 出站模式（已经是界面语言）。
  final String? mode;

  /// 上行、下行网速，带单位（如「1.2 MB/s」）；还没有数据时为 null。
  final String? uplink;
  final String? downlink;

  /// 上一次没连上的类别；不为 null 时只写失败原因。
  final VpnErrorKind? failure;

  /// 失败时「看日志」点了做什么。
  final VoidCallback? onLogs;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final small = TextStyle(fontSize: AppType.s12, height: 1.35, color: tone.mut);
    final failure = this.failure;
    if (failure != null) {
      final reason = switch (failure) {
        VpnErrorKind.permissionDenied => l10n.connectFailNoPermission,
        VpnErrorKind.ruleSetDownload => l10n.connectFailRuleSet,
        VpnErrorKind.other => l10n.connectFailed,
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 出现时读给读屏：提示条消失以后，这里是唯一还留着原因的地方
          Semantics(
            liveRegion: true,
            child: Text(
              reason,
              key: const ValueKey('desktop-status-failure'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: small.copyWith(color: tone.bad, fontWeight: FontWeight.w600),
            ),
          ),
          if (onLogs != null)
            TextButton(
              key: const ValueKey('desktop-status-logs'),
              onPressed: onLogs,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 32),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: tone.ink,
                textStyle: const TextStyle(fontSize: AppType.s12, fontWeight: FontWeight.w700),
              ),
              child: Text(l10n.viewLogs),
            ),
        ],
      );
    }
    final node = this.node;
    if (node == null && mode == null) return const SizedBox.shrink();
    final up = uplink, down = downlink;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (node != null)
          Text(
            splitNodeName(node).primary,
            key: const ValueKey('desktop-status-node'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            semanticsLabel: '${l10n.selectedProxy}${l10n.a11ySeparator}${spokenNodeName(node, l10n.a11ySeparator)}',
            style: TextStyle(fontSize: AppType.s13, fontWeight: FontWeight.w700, color: tone.ink),
          ),
        Text(
          [?mode, if (up != null && down != null) '↑ $up  ↓ $down'].join(' · '),
          key: const ValueKey('desktop-status-line'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: small.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      ],
    );
  }
}
