import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/snack_bar_util.dart';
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
        AppLogger.e('Vpn Error: ${state.error}', error: state.error);
        SnackBarUtil.showError('${state.error}');
      },
      child: child,
    );
  }
}
