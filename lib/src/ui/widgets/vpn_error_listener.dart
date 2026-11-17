import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// 全局内核错误监听：VPN 异常停止或命令失败时弹 SnackBar。
///
/// 与 fff_vpn 的 MyApp 根级 BlocListener 对齐；独立成 widget 便于测试。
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
        // 规则集首连下载失败翻译为可读提示；其余错误保持原文。
        // 本地化 context 取自 MaterialApp 之下的 scaffoldMessengerKey。
        final BuildContext? localizationsContext = SnackBarUtil.messengerContext;
        // 拒绝 VPN 授权同样翻译，不把 PlatformException 原文给用户。
        final String message = switch (localizationsContext) {
          null => raw,
          final ctx when VpnErrorText.isRuleSetDownloadError(raw) =>
            S.of(ctx).vpnRuleSetDownloadFailed,
          final ctx when VpnErrorText.isVpnPermissionDenied(raw) =>
            S.of(ctx).vpnPermissionDenied,
          _ => raw,
        };
        SnackBarUtil.showError(message);
      },
      child: child,
    );
  }
}
