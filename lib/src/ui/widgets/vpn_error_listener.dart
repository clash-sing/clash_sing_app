import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart' show DesktopDialogRoute;
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/desktop/tray_binding.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:clash_sing_app/src/tv/tv_detect.dart';
import 'package:clash_sing_app/src/ui/home/mobile/home_page_mobile.dart' show desktopHomeShowsFailure;
import 'package:clash_sing_app/src/ui/home/tv/home_page_tv.dart' show tvHomeShowsFailure;
import 'package:clash_sing_app/src/ui/main/mobile/power_hint.dart';
import 'package:clash_sing_app/src/ui/widgets/responsive_layout.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// 全局内核错误监听：VPN 异常停止或命令失败时弹 SnackBar。
///
/// 例外：手机形态下没有 VPN 权限、或者连接失败认得出原因，并且电源键上方那一行写得出来时不弹，
/// 只给读屏播报一次（见 `powerHintCanShowFailure`；规则集下载失败、读不到配置文件照旧弹）。电视上连接失败、主屏露在外面、电源键下面写得出原因时
/// （没给 VPN 权限、规则集下载失败）也不弹，只播报一次（见 `tvHomeShowsFailure`）。
/// 桌面端窗口收着（在托盘里或最小化）时连接失败也不弹，原因首页和托盘的提示文字里都写着；
/// 主页露在外面、上面没有对话框时同样不弹（见 `desktopHomeShowsFailure`）。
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
        // 窗口收着时不出帧，提示条要等窗口打开才出现。连接失败的原因首页和托盘都写着，那时也可能早已连上，
        // 不弹；别的命令出错（断开、切节点、切模式）没有别处写，照弹
        if (state.errorIsFailure && isDesktopPlatform && !trayWindowVisible()) return;
        // 主页露在外面时，原因和「重试」就写在上面，读屏也会读到。主页上开着对话框时原因被压暗、盖住，照弹
        if (state.errorIsFailure && desktopHomeShowsFailure.value && DesktopDialogRoute.open.value == 0) return;
        // 给人看的提示按类别写：没给 VPN 权限、规则集下载失败各有一句话；
        // 其它错误认得出的写一句话，认不出的写原因（去掉异常的外壳），连接失败时前面加「连接失败：」。
        // 完整的原始文本只进日志。
        // 本地化 context 取自 MaterialApp 之下的 scaffoldMessengerKey。
        final BuildContext? localizationsContext = SnackBarUtil.messengerContext;
        final VpnErrorKind kind = VpnErrorText.kindOf(raw);
        // 手机形态下电源键上方那一行写得出原因（在主页、没被盖住，没给 VPN 权限或认得出的连接失败）：
        // 已经写在那里，而且一直留着。提示条出现的位置正好盖住它，同一件事说两遍，所以不弹；
        // 读屏用播报说一次。那一行写不出来时（在别的页点的电源键、认不出原因）照旧弹。
        if (powerHintCanShowFailure.value &&
            localizationsContext != null &&
            ResponsiveLayout.isMobile(localizationsContext) &&
            !TvDetectService.instance.isTv) {
          final l10n = S.of(localizationsContext);
          final String? said = switch (kind) {
            VpnErrorKind.permissionDenied => l10n.connectFailThen(l10n.connectFailNoPermission, l10n.retryHintAllowVpn),
            VpnErrorKind.other when state.errorIsFailure => VpnErrorText.sentenceOf(l10n, raw),
            _ => null,
          };
          if (said != null) {
            SemanticsService.sendAnnouncement(
              View.of(localizationsContext),
              said,
              Directionality.of(localizationsContext),
            );
            return;
          }
        }
        // 电视：连接失败的原因主屏电源键下面已经写了、一直留着，主屏露在外面时右上角再弹一条是
        // 同一件事说两遍。主屏写不出原因的（别的连接失败只写「连接失败」）、人不在主屏上的（在订阅页、
        // 设置页换订阅或改设置引起重载失败）和别的命令出错照弹
        if (TvDetectService.instance.isTv &&
            tvHomeShowsFailure.value &&
            state.errorIsFailure &&
            (kind == VpnErrorKind.permissionDenied || kind == VpnErrorKind.ruleSetDownload) &&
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
                VpnErrorKind.configMissing => S.of(localizationsContext).connectFailNoConfig,
                VpnErrorKind.kernelFiles => S.of(localizationsContext).connectFailKernelFiles,
                // 别的命令（切节点、切模式）直接找内核，连不上说明不了系统服务的事
                VpnErrorKind.serviceNotRunning when state.errorIsFailure => S.of(localizationsContext).connectFailNoService,
                // 这一条错误就是连接失败本身才写「连接失败：」。别的命令出错（切节点、切模式、
                // 断开失败）只写原因；上一次连接失败的记录还留着时也一样
                _ => state.errorIsFailure
                    ? VpnErrorText.sentenceOf(S.of(localizationsContext), raw) ??
                          S.of(localizationsContext).connectFailedWith(reason)
                    : reason,
              };
        SnackBarUtil.showError(message);
      },
      child: child,
    );
  }
}
