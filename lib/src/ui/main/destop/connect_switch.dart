import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上的连接开关（侧栏底部）。
///
/// 手机上是一颗大的圆电源键：拇指够得着、按得准。电脑上用鼠标，同一件事是一个开关：
/// 关着时滑块在左、轨道是灰的；开着时滑块在右、轨道是蓝的。正在连接或断开时滑块已经在
/// 要去的那一边，上面转着一圈，表示还没到位。正在连接时点它是取消这一次连接；正在断开时
/// 点了没有反应。连接失败时轨道带一点报警红，滑块上一个红的「!」。没有订阅时滑块上是加号，点了
/// 去添加订阅。
class ConnectSwitch extends StatefulWidget {
  const ConnectSwitch({super.key, required this.phase, required this.onTap, this.enabled = true});

  final ConnectionPhase phase;
  final VoidCallback onTap;

  /// 没有订阅时为 false：滑块上画加号，仍然能点（去添加订阅）。
  final bool enabled;

  /// 轨道四周可点的一圈有多宽。
  static const double inset = 5;

  /// 连同可点的一圈占多宽。
  static const double extent = _ConnectSwitchState._width + inset * 2;

  @override
  State<ConnectSwitch> createState() => _ConnectSwitchState();
}

class _ConnectSwitchState extends State<ConnectSwitch> with SingleTickerProviderStateMixin {
  static const double _width = DesktopLook.toggleWidth;
  static const double _height = DesktopLook.toggleHeight;
  static const double _knob = 20;

  bool _focused = false;

  /// 被提示时鼓一下（没连接时点了节点、第一个订阅刚加好）：告诉人开关在这里。
  late final AnimationController _nudge = AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.14).chain(CurveTween(curve: Curves.easeOut)), weight: 40),
    TweenSequenceItem(tween: Tween(begin: 1.14, end: 1.0).chain(CurveTween(curve: Curves.easeIn)), weight: 60),
  ]).animate(_nudge);

  @override
  void initState() {
    super.initState();
    powerNudge.addListener(_onNudge);
  }

  @override
  void dispose() {
    powerNudge.removeListener(_onNudge);
    _nudge.dispose();
    super.dispose();
  }

  void _onNudge() {
    if (!mounted || MediaQuery.disableAnimationsOf(context)) return;
    _nudge.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final phase = widget.phase;
    // 滑块在哪一边：正在连接时已经在右边，正在断开时已经在左边
    final on = phase == ConnectionPhase.connected || phase == ConnectionPhase.connecting;
    final busy = phase == ConnectionPhase.connecting || phase == ConnectionPhase.disconnecting;
    final failed = phase == ConnectionPhase.failed;
    final still = MediaQuery.disableAnimationsOf(context);
    final duration = still ? Duration.zero : Motion.select;
    // 关掉时轨道先变灰：深蓝还在往下退，开关已经说「关了」
    final trackDuration = still || on ? duration : Motion.fade;
    // 正在断开时不接点击；正在连接时接（取消这一次连接）
    final blocked = phase == ConnectionPhase.disconnecting;
    final onTap = blocked ? null : widget.onTap;
    final off = WindowFrame.switchOff(Theme.of(context).brightness);
    // 滑块关着时是白的；上面的圈和加号用品牌蓝，失败的「!」用浅色主题的报警红（深色主题的那个是浅红，白底上看不清）
    const knob = Color(0xFFFFFFFF), mark = AppTone.brand;
    final alarm = AppTone.resolve(Brightness.light, connected: false).bad;
    return Semantics(
      container: true,
      button: true,
      enabled: !blocked,
      // 没有订阅时它不是开关（点了去添加订阅）：不报开和关
      toggled: widget.enabled ? phase == ConnectionPhase.connected : null,
      // 名称说点了会怎样；和开关的状态同一个方向（开着说「断开」）
      label: !widget.enabled
          ? l10n.addSubscription
          : (phase == ConnectionPhase.connected || phase == ConnectionPhase.disconnecting)
          ? l10n.actionDisconnect
          : phase == ConnectionPhase.connecting
          ? l10n.actionCancelConnect
          : l10n.actionConnect,
      // 连接失败：滑块上的「!」读屏看不到，窄侧栏里也没有状态词。只给值，不主动播报
      value: widget.enabled && failed ? l10n.connectFailed : null,
      onTap: onTap,
      child: FocusableActionDetector(
        enabled: !blocked,
        mouseCursor: blocked ? MouseCursor.defer : SystemMouseCursors.basic,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) => onTap?.call())},
        onShowFocusHighlight: (v) {
          if (mounted && _focused != v) setState(() => _focused = v);
        },
        // 名称和动作在外面给了，里面的不再读。只排除内容：键盘焦点的标志由上面那一层给出，读屏靠它跟着焦点走
        child: ExcludeSemantics(child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          // 可点的范围比看得见的轨道大一圈
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: DecoratedBox(
              // 键盘焦点：轨道外面一圈
              decoration: ShapeDecoration(
                shape: StadiumBorder(
                  side: _focused ? BorderSide(color: tone.sel, width: 2) : BorderSide.none,
                ),
              ),
              child: Padding(
                key: _focused ? const ValueKey('connect-switch-focus') : null,
                padding: const EdgeInsets.all(3),
                child: ScaleTransition(
                  scale: _scale,
                  child: AnimatedContainer(
                      key: const ValueKey('connect-switch-track'),
                      duration: trackDuration,
                      curve: Motion.slide,
                      width: _width,
                      height: _height,
                      padding: const EdgeInsets.all((_height - _knob) / 2),
                      decoration: ShapeDecoration(
                        shape: const StadiumBorder(),
                        // 没连上：带一点报警红
                        color: on
                            ? tone.power
                            : failed
                            ? WindowFrame.switchFailed(Theme.of(context).brightness, tone.bad)
                            : off,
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
                            color: on ? tone.onPower : knob,
                            boxShadow: [
                              BoxShadow(color: tone.shadow.withValues(alpha: 0.2), blurRadius: 3, offset: const Offset(0, 1)),
                            ],
                          ),
                          // 还没到位：滑块上转一圈。没有订阅：画一个加号（点了去添加订阅）。
                          // 不用整体变淡来表示：变淡以后轨道和底色分不开。
                          // 连接失败：画一个报警红的「!」。窄侧栏里没有状态词，只差轨道颜色分不出和没连接
                          child: !widget.enabled
                              ? const Icon(CsIcons.add, size: 14, color: mark)
                              : busy
                              ? Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: still
                                      ? Center(
                                          child: Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(shape: BoxShape.circle, color: on ? tone.power : mark),
                                          ),
                                        )
                                      : CircularProgressIndicator(strokeWidth: 2, color: on ? tone.power : mark),
                                )
                              : failed
                              ? Center(
                                  key: const ValueKey('connect-switch-failed'),
                                  child: Text(
                                    '!',
                                    textScaler: TextScaler.noScaling,
                                    style: TextStyle(fontSize: 14, height: 1, fontWeight: FontWeight.w800, color: alarm),
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ),
                ),
              ),
            ),
          ),
        )),
      ),
    );
  }
}
