import 'package:clash_sing_app/src/desktop/speed_history.dart';
import 'package:clash_sing_app/src/blocs/log/log_cubit.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面上的日志：从开始连接那一刻就收，断开以后留着。
///
/// 手机上日志是进了日志页才收、出来就丢。桌面上人是连不上了才想起来看日志的：
/// 那时候再进日志页，要看的那几行已经过去了。所以桌面上由应用自己拿着一份，
/// 日志页（主框架里的那一页、设置里进去的那一页）看的都是它。条数有上限，见 [LogCubit.maxLogs]。
abstract final class DesktopLog {
  static LogCubit? _cubit;

  /// 应用拿着的那一份；第一次用到时才建。
  static LogCubit get cubit => _cubit ??= LogCubit(resident: true);

  /// 测试里换成自己的（或者清掉）。
  @visibleForTesting
  static set cubit(LogCubit? value) => _cubit = value;

  /// 上一次没连上的原因（去掉异常外壳的第一行，不截断）；连上、重新开始连接、换订阅以后清掉。
  ///
  /// 提示条几秒就消失，这一行留着：侧栏和托盘提示写的就是它。「没有权限」「规则集下载失败」
  /// 这两类有固定的说法，其余的失败只有这一行说得出为什么。
  static final ValueNotifier<String?> failureReason = ValueNotifier(null);
}

/// 开始连接的时候让 [DesktopLog] 开始收日志，并把连接失败的原因留下来。只在桌面平台做事。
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

  /// 开始连接（还没连上）就收：第一次连接就失败时，要看的正是这一段。
  void _startIfActive(ProxyState state) {
    if (!_enabled || state is ProxyStopped) return;
    final cubit = DesktopLog.cubit;
    // 在设置里改过日志级别的话，从这一次连接起按新的来
    cubit.refreshLevels();
    if (!cubit.state.isListening) cubit.beginListening();
  }

  void _onState(VpnState previous, VpnState state) {
    LiveTraffic.track(previous, state);
    if (previous.proxyState is ProxyStopped && state.proxyState is! ProxyStopped) _startIfActive(state.proxyState);
    final error = state.error;
    if (error != null && state.errorIsFailure && error != previous.error) {
      // 这一条错误就是连接失败本身：原因留下来，并写进日志（来看日志的人找的就是这一行）。
      // 不截断：Windows helper 透出的错误很长，认「怎么办」的特征在后半段
      final reason = VpnErrorText.reasonOf('$error', truncate: false);
      DesktopLog.failureReason.value = reason;
      DesktopLog.cubit.addLocal(reason);
    }
    if (state.failure == null && DesktopLog.failureReason.value != null) DesktopLog.failureReason.value = null;
  }

  @override
  void initState() {
    super.initState();
    // 应用启动时可能已经连着（开机自启、退出时保持代理）
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _startIfActive(context.read<VpnBloc>().state.proxyState);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_enabled) return widget.child;
    return BlocListener<VpnBloc, VpnState>(
      // listener 拿不到上一个状态：在 listenWhen 里处理（它每次状态变化都会被调用一次）
      listenWhen: (previous, current) {
        _onState(previous, current);
        return false;
      },
      listener: (context, state) {},
      child: widget.child,
    );
  }
}
