import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/main/mobile/power_hint.dart';
import 'package:clash_sing_app/src/ui/widgets/responsive_layout.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// 全局内核错误监听：VPN 异常停止或命令失败时弹 SnackBar。
///
/// 例外：手机形态下没有 VPN 权限、并且电源键上方那一行写得出来时不弹，只给读屏播报一次
/// （见 `powerHintCanShowFailure`）。电视上连接失败、主屏电源键下面写得出原因时（没给 VPN 权限、
/// 规则集下载失败）也不弹，只播报一次：电视上只能在主屏连接，失败时人就在主屏上。
///
/// 根级 BlocListener；独立成 widget 便于测试。
class VpnErrorListener extends StatelessWidget {
  const VpnErrorListener({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return BlocListener<VpnBloc, VpnState>(
      listenWhen: (previous, current) =>
          previous.error != current.error && current.error != null,
      listener: (context, state) {
        final String raw = '${state.error}';
        AppLogger.e('Vpn Error: $raw', error: state.error);
        // 给人看的提示按类别写：没给 VPN 权限、规则集下载失败各有一句话；
        // 其它错误写原因（去掉异常的外壳），连接失败时前面加「连接失败：」。原始文本只进日志。
        // 本地化 context 取自 MaterialApp 之下的 scaffoldMessengerKey。
        final BuildContext? localizationsContext = SnackBarUtil.messengerContext;
        final VpnErrorKind kind = VpnErrorText.kindOf(raw);
        // 手机形态下没给 VPN 权限、电源键上方那一行写得出来（在主页、没被盖住）：原因和怎么办
        // 已经写在那里，而且一直留着。提示条出现的位置正好盖住它，同一件事说两遍，所以不弹；
        // 读屏用播报说一次。那一行写不出来时（在别的页点的电源键）照旧弹。
        if (kind == VpnErrorKind.permissionDenied &&
            powerHintCanShowFailure.value &&
            localizationsContext != null &&
            ResponsiveLayout.isMobile(localizationsContext) &&
            !TvDetectService.instance.isTv) {
          final l10n = S.of(localizationsContext);
          SemanticsService.sendAnnouncement(
            View.of(localizationsContext),
            l10n.connectFailThen(l10n.connectFailNoPermission, l10n.retryHintAllowVpn),
            Directionality.of(localizationsContext),
          );
          return;
        }
        // 电视：连接失败的原因主屏电源键下面已经写了、一直留着，右上角再弹一条是同一件事说两遍。
        // 主屏写不出原因的（别的连接失败只写「连接失败」）和别的命令出错照弹
        if (TvDetectService.instance.isTv &&
            state.errorIsFailure &&
            kind != VpnErrorKind.other &&
            localizationsContext != null) {
          final l10n = S.of(localizationsContext);
          SemanticsService.sendAnnouncement(
            View.of(localizationsContext),
            kind == VpnErrorKind.permissionDenied
                ? l10n.connectFailThen(l10n.connectFailNoPermission, l10n.tvPressToRetryAllowVpn)
                : l10n.connectFailThen(l10n.connectFailRuleSet, l10n.tvPressToRetry),
            Directionality.of(localizationsContext),
          );
          return;
        }
        final String reason = VpnErrorText.reasonOf(raw);
        final String message = localizationsContext == null
            ? reason
            : switch (kind) {
                VpnErrorKind.permissionDenied =>
                  S.of(localizationsContext).vpnPermissionDenied,
                VpnErrorKind.ruleSetDownload =>
                  S.of(localizationsContext).vpnRuleSetDownloadFailed,
                // 这一条错误就是连接失败本身才写「连接失败：」。别的命令出错（切节点、切模式、
                // 断开失败）只写原因；上一次连接失败的记录还留着时也一样
                VpnErrorKind.other =>
                  state.errorIsFailure ? S.of(localizationsContext).connectFailedWith(reason) : reason,
              };
        SnackBarUtil.showError(message);
      },
      child: child,
    );
  }
}
