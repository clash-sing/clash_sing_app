import 'dart:math' as math;

import 'package:clash_sing_app/src/theme/cs_icons.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 电源键：整个 App 唯一的开关，每一页都在底部栏的右端。
///
/// 未连接是空心圆；连接中外圈转；已连接是实心；失败时走四拍
/// （外圈变红收拢、晃两下、一圈红环散开、红色停一会儿再退回去）。
class PowerButton extends StatefulWidget {
  const PowerButton({
    super.key,
    required this.phase,
    required this.onTap,
    this.enabled = true,
    this.direct = false,
  });

  final ConnectionPhase phase;

  /// 点按。断开中不会回调。
  final VoidCallback onTap;

  /// 没有订阅时为 false：看起来是灰的，但仍然可以点（点了去添加订阅）。
  final bool enabled;

  /// 连着、出站模式是直连：读屏名称是「直连中」。
  final bool direct;

  static const double size = 56;

  /// 没有订阅时整键变淡到这个程度（它这时是「添加订阅」，仍然能点）。
  /// 不能再淡：圆环对底部栏要有 3:1（0.45 时浅色 2.73、深色 2.81，不够）。
  static const double disabledOpacity = 0.5;

  @override
  State<PowerButton> createState() => _PowerButtonState();
}

class _PowerButtonState extends State<PowerButton> with TickerProviderStateMixin {
  /// 失败的前三拍，共 760 毫秒。
  late final AnimationController _fail = AnimationController(vsync: this, duration: const Duration(milliseconds: 760));

  /// 被提示时鼓一下。
  late final AnimationController _nudge = AnimationController(vsync: this, duration: const Duration(milliseconds: 480));
  bool _hot = false;
  int _hotToken = 0;

  @override
  void initState() {
    super.initState();
    powerNudge.addListener(_onNudge);
  }

  @override
  void didUpdateWidget(PowerButton old) {
    super.didUpdateWidget(old);
    if (old.phase == widget.phase) return;
    if (widget.phase == ConnectionPhase.failed) {
      _startFail();
    } else if (_hot) {
      _hotToken++;
      setState(() => _hot = false);
    }
    if (widget.phase == ConnectionPhase.connected && old.phase == ConnectionPhase.connecting) {
      HapticFeedback.mediumImpact();
    }
  }

  void _startFail() {
    final still = MediaQuery.disableAnimationsOf(context);
    final token = ++_hotToken;
    setState(() => _hot = true);
    HapticFeedback.heavyImpact();
    if (!still) _fail.forward(from: 0);
    // 红色停 1.2 秒再退回去：一直红着像是按钮坏了
    Future<void>.delayed(const Duration(milliseconds: 1960), () {
      if (mounted && token == _hotToken) setState(() => _hot = false);
    });
  }

  void _onNudge() {
    if (!mounted || _busy) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _nudge.forward(from: 0);
  }

  bool get _busy =>
      widget.phase == ConnectionPhase.connecting || widget.phase == ConnectionPhase.disconnecting;

  /// 连接中能点（取消这一次连接），断开中不能。
  bool get _blocked => widget.phase == ConnectionPhase.disconnecting;

  @override
  void dispose() {
    powerNudge.removeListener(_onNudge);
    _fail.dispose();
    _nudge.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final connected = widget.phase == ConnectionPhase.connected;
    final label = switch (widget.phase) {
      ConnectionPhase.idle => widget.enabled ? l10n.notConnected : l10n.addSubscription,
      // 点了是取消，读动作；「连接中」由 PhaseAnnouncer 播报
      ConnectionPhase.connecting => l10n.actionCancelConnect,
      ConnectionPhase.connected => widget.direct ? l10n.connectedDirect : l10n.connected,
      // 读屏名称：「断开连接」听起来像一颗停用的按钮，读状态
      ConnectionPhase.disconnecting => l10n.a11yDisconnecting,
      ConnectionPhase.failed => l10n.connectFailed,
    };
    final still = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      key: const ValueKey('power-button'),
      container: true,
      button: true,
      focusable: true,
      enabled: !_blocked,
      // 没有订阅时它是「添加订阅」按钮，不是开关
      toggled: widget.enabled ? (connected || widget.phase == ConnectionPhase.connecting) : null,
      label: label,
      onTap: _blocked ? null : widget.onTap,
      excludeSemantics: true,
      child: AnimatedOpacity(
        opacity: widget.enabled ? 1 : PowerButton.disabledOpacity,
        duration: Motion.fade,
        child: AnimatedBuilder(
          animation: Listenable.merge([_fail, _nudge]),
          builder: (context, child) {
            // 第二拍：晃两下（240 到 520 毫秒）
            final shakeT = ((_fail.value * 760 - 240) / 280).clamp(0.0, 1.0);
            final dx = _fail.isAnimating ? math.sin(shakeT * math.pi * 3) * 6 * (1 - shakeT) : 0.0;
            final nudge = _nudge.isAnimating ? 1 + 0.08 * math.sin(Motion.slide.transform(_nudge.value) * math.pi) : 1.0;
            return Transform.translate(
              offset: Offset(dx, 0),
              child: Transform.scale(
                scale: nudge,
                child: CustomPaint(
                  foregroundPainter: _RingsPainter(
                    fail: _fail.isAnimating ? _fail.value : null,
                    nudge: _nudge.isAnimating ? _nudge.value : null,
                    bad: tone.bad,
                    sel: tone.sel,
                  ),
                  child: child,
                ),
              ),
            );
          },
          child: SizedBox.square(
            dimension: PowerButton.size,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                if (_busy)
                  Positioned(
                    left: -5,
                    top: -5,
                    right: -5,
                    bottom: -5,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: tone.sel,
                      backgroundColor: Colors.transparent,
                    ),
                  ),
                Pressable(
                  focusRadius: const BorderRadius.all(Radius.circular(999)),
                  scale: 0.94,
                  onTap: _blocked ? null : widget.onTap,
                  // 填充、描边、图标直接取当时主题里的颜色。连接 / 断开时整套配色由根部的
                  // AnimatedTheme 自己在渐变；这里再套一层隐式动画去追一个每一帧都在变的
                  // 目标，会拖到一秒以后才到位，四周都蓝了它还是白的。
                  // 自己做动画的只有两样：失败时变红的程度，连着时光晕的深浅
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: _hot ? 1 : 0),
                    duration: still ? Duration.zero : const Duration(milliseconds: 240),
                    builder: (context, hot, _) => TweenAnimationBuilder<double>(
                      tween: Tween(end: connected ? 1 : 0),
                      duration: still ? Duration.zero : Motion.tone,
                      builder: (context, glow, _) => DecoratedBox(
                        key: const ValueKey('power-fill'),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: tone.power,
                          border: Border.all(color: Color.lerp(tone.powerRing, tone.bad, hot)!, width: 2),
                          boxShadow: glow > 0
                              ? [
                                  BoxShadow(
                                    color: tone.power.withValues(alpha: 0.5 * glow),
                                    blurRadius: 16,
                                    offset: const Offset(0, 6),
                                  ),
                                ]
                              : const [],
                        ),
                        child: SizedBox.square(
                          dimension: PowerButton.size,
                          child: Icon(CsIcons.power, size: 26, color: Color.lerp(tone.onPower, tone.bad, hot)),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 失败时收拢的红色外圈和散开一次的红环；被提示时散开一次的深蓝细环。
class _RingsPainter extends CustomPainter {
  _RingsPainter({required this.fail, required this.nudge, required this.bad, required this.sel});

  final double? fail;
  final double? nudge;
  final Color bad;
  final Color sel;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final f = fail;
    if (f != null) {
      // 第一拍：外圈变红、收拢（0 到 240 毫秒）
      final a = (f * 760 / 240).clamp(0.0, 1.0);
      if (a < 1) {
        final p = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = bad.withValues(alpha: 1 - a);
        canvas.drawArc(
          Rect.fromCircle(center: c, radius: (r + 3.5) * (1 - 0.18 * a)),
          -math.pi / 2 + a * 3.5,
          math.pi,
          false,
          p,
        );
      }
      // 第三拍：一圈红环散开一次（240 到 720 毫秒）
      final b = ((f * 760 - 240) / 480).clamp(0.0, 1.0);
      if (b > 0 && b < 1) {
        final e = Curves.easeOut.transform(b);
        canvas.drawCircle(
          c,
          r * (1 + 0.75 * e),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = bad.withValues(alpha: 0.7 * (1 - e)),
        );
      }
    }
    final n = nudge;
    if (n != null && n > 0 && n < 1) {
      final e = Curves.easeOut.transform(n);
      canvas.drawCircle(
        c,
        r * (1 + 0.75 * e),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = sel.withValues(alpha: 0.7 * (1 - e)),
      );
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.fail != fail || old.nudge != nudge || old.bad != bad || old.sel != sel;
}
