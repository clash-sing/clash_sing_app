import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上的连接开关（侧栏底部）。
///
/// 手机上是一颗大的圆电源键：拇指够得着、按得准。电脑上用鼠标，同一件事是一个开关：
/// 关着时滑块在左、轨道是灰的；开着时滑块在右、轨道是电源键的蓝。正在连接或断开时滑块
/// 已经在要去的那一边，上面转着一圈，表示还没到位。没有订阅时变淡，点了去添加订阅。
class ConnectSwitch extends StatelessWidget {
  const ConnectSwitch({super.key, required this.phase, required this.onTap, this.enabled = true});

  final ConnectionPhase phase;
  final VoidCallback onTap;

  /// 没有订阅时为 false：变淡，仍然能点（去添加订阅）。
  final bool enabled;

  static const double _width = 46;
  static const double _height = 26;
  static const double _knob = 20;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    // 滑块在哪一边：正在连接时已经在右边，正在断开时已经在左边
    final on = phase == ConnectionPhase.connected || phase == ConnectionPhase.connecting;
    final busy = phase == ConnectionPhase.connecting || phase == ConnectionPhase.disconnecting;
    final still = MediaQuery.disableAnimationsOf(context);
    final duration = still ? Duration.zero : Motion.select;
    return Semantics(
      container: true,
      button: true,
      toggled: phase == ConnectionPhase.connected,
      label: on ? l10n.actionDisconnect : l10n.actionConnect,
      onTap: onTap,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onTap())},
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          // 可点的范围比看得见的轨道大一圈
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Opacity(
              opacity: enabled ? 1 : 0.45,
              child: AnimatedContainer(
                key: const ValueKey('connect-switch-track'),
                duration: duration,
                curve: Motion.slide,
                width: _width,
                height: _height,
                padding: const EdgeInsets.all((_height - _knob) / 2),
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  // 开着：电源键的颜色。关着：一条灰的轨道
                  color: on ? tone.sel : tone.track,
                ),
                child: AnimatedAlign(
                  duration: duration,
                  curve: Motion.slide,
                  alignment: on ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                  child: Container(
                    width: _knob,
                    height: _knob,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: on ? tone.onSel : tone.page,
                      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1))],
                    ),
                    // 还没到位：滑块上转一圈
                    child: busy
                        ? Padding(
                            padding: const EdgeInsets.all(4),
                            child: still
                                ? Center(
                                    child: Container(
                                      width: 6,
                                      height: 6,
                                      decoration: BoxDecoration(shape: BoxShape.circle, color: tone.mut),
                                    ),
                                  )
                                : CircularProgressIndicator(strokeWidth: 2, color: on ? tone.sel : tone.mut),
                          )
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
