import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面上的日志：从连上那一刻就开始收，断开以后留着。
///
/// 手机上日志是进了日志页才收、出来就丢。桌面上人是连不上了才想起来看日志的：
/// 那时候再进日志页，要看的那几行已经过去了。所以桌面上由应用自己拿着一份，
/// 日志页（主框架里的那一页、设置里进去的那一页）看的都是它。条数有上限，见 [LogCubit.maxLogs]。
abstract final class DesktopLog {
  static LogCubit? _cubit;

  /// 应用拿着的那一份；第一次用到时才建。
  static LogCubit get cubit => _cubit ??= LogCubit();

  /// 测试里换成自己的（或者清掉）。
  @visibleForTesting
  static set cubit(LogCubit? value) => _cubit = value;
}

/// 连上的时候让 [DesktopLog] 开始收日志。只在桌面平台做事。
class DesktopLogBinding extends StatefulWidget {
  const DesktopLogBinding({super.key, required this.child, this.enabled});

  final Widget child;

  /// 测试里指定；不给就看实际平台。
  final bool? enabled;

  @override
  State<DesktopLogBinding> createState() => _DesktopLogBindingState();
}

class _DesktopLogBindingState extends State<DesktopLogBinding> {
  bool get _enabled => widget.enabled ?? isDesktopPlatform;

  void _startIfRunning(ProxyState state) {
    if (!_enabled || state is! ProxyStarted) return;
    final cubit = DesktopLog.cubit;
    if (!cubit.state.isListening) cubit.beginListening();
  }

  @override
  void initState() {
    super.initState();
    // 应用启动时可能已经连着（开机自启、退出时保持代理）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startIfRunning(context.read<VpnBloc>().state.proxyState);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_enabled) return widget.child;
    return BlocListener<VpnBloc, VpnState>(
      listenWhen: (previous, current) =>
          previous.proxyState is! ProxyStarted && current.proxyState is ProxyStarted,
      listener: (context, state) => _startIfRunning(state.proxyState),
      child: widget.child,
    );
  }
}
