import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/desktop_platform.dart';
import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/blocs/vpn/vpn_bloc.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/utils/bytes_format.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:material_ui/material_ui.dart';

/// 最近一段时间每秒的上下行速度（字节每秒）。只留最近 [capacity] 个。
class SpeedSamples {
  static const int capacity = 60;

  final List<int> _down = [];
  final List<int> _up = [];

  int get length => _down.length;
  int downAt(int i) => _down[i];
  int upAt(int i) => _up[i];

  void add({required int down, required int up}) {
    _down.add(down);
    _up.add(up);
    if (_down.length > capacity) {
      _down.removeAt(0);
      _up.removeAt(0);
    }
  }

  void clear() {
    _down.clear();
    _up.clear();
  }

  /// 这一段里最大的一个速度：图的量程。全是 0 时返回 1，不除以零。
  int get peak {
    var m = 1;
    for (var i = 0; i < _down.length; i++) {
      m = math.max(m, math.max(_down[i], _up[i]));
    }
    return m;
  }
}

/// 手上的流量状态是不是这一次连接自己的。
///
/// 连接状态里留着上一次连接最后一条流量状态：新连接刚连上、它自己的第一条还没到时，读到的
/// 是那一条。鼠标操作的平台上常驻的绑定（见 DesktopLogBinding）每次状态变化都来报一次；
/// 图表、侧栏、窄窗口的读数都看这里，不各判各的。
abstract final class LiveTraffic {
  static final ValueNotifier<bool> fresh = ValueNotifier(false);

  static void track(VpnState previous, VpnState current) {
    if (current.proxyState is! ProxyStarted) {
      fresh.value = false;
    } else if (previous.proxyState is ProxyStarted && !identical(previous.clientStatus, current.clientStatus)) {
      // 连着的时候状态对象换了：是这一次连接自己的
      fresh.value = true;
    }
  }
}

/// 此刻的网速和最近一分钟的走势。
///
/// 主页那一排格子里的一格。上面是下行、上行两个数；下面一排细柱，一秒一根，深色是下行，
/// 叠在上面浅色的是上行。
/// 量程跟着这一分钟里最大的一个走。断开以后清空。
class SpeedHistory extends StatefulWidget {
  const SpeedHistory({super.key});

  @override
  State<SpeedHistory> createState() => _SpeedHistoryState();
}

class _SpeedHistoryState extends State<SpeedHistory> {
  final _samples = SpeedSamples();
  final _tick = ValueNotifier(0);

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  void _onState(VpnState state) {
    final status = state.clientStatus;
    if (state.proxyState is! ProxyStarted) {
      if (_samples.length > 0) {
        _samples.clear();
        _tick.value++;
      }
      return;
    }
    if ((isDesktopPlatform && !LiveTraffic.fresh.value) || status == null || !status.trafficAvailable) return;
    _samples.add(down: status.downlink, up: status.uplink);
    _tick.value++;
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final l10n = S.of(context);
    final status = context.select<VpnBloc, ClientStatus?>((b) => b.state.clientStatus);
    final live = (!isDesktopPlatform || LiveTraffic.fresh.value) && status != null && status.trafficAvailable;
    String speed(int bytes) => '${BytesFormat.format(bytes, decimals: 1)}/s';
    final number = TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w700,
      color: tone.ink,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final arrow = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tone.mut);
    Widget reading(String mark, String value) => Text.rich(
      TextSpan(text: '$mark ', style: arrow, children: [TextSpan(text: value, style: number)]),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return BlocListener<VpnBloc, VpnState>(
      // 内核每秒报一次状态：每来一次记一个点
      // 新不新由 LiveTraffic 判断（常驻的绑定先于这里收到同一次状态变化）
      listenWhen: (previous, current) =>
          !identical(previous.clientStatus, current.clientStatus) || previous.proxyState != current.proxyState,
      listener: (context, state) {
        _onState(state);
        if (mounted) setState(() {});
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          // 读屏：读成一句，不读箭头；不设 liveRegion（每秒都在变）
          Semantics(
            label: live
                ? l10n.a11ySpeed(
                    BytesFormat.format(status.uplink, decimals: 1),
                    BytesFormat.format(status.downlink, decimals: 1),
                  )
                : null,
            child: ExcludeSemantics(
              // 格子够宽时两个数并排；窄的时候各占一行，都写得全
              child: LayoutBuilder(
                builder: (context, box) {
                  final down = reading('↓', live ? speed(status.downlink) : '--');
                  final up = reading('↑', live ? speed(status.uplink) : '--');
                  if (box.maxWidth >= 230) {
                    return Row(children: [Flexible(child: down), const SizedBox(width: 14), Flexible(child: up)]);
                  }
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [down, up]);
                },
              ),
            ),
          ),
          const SizedBox(height: 6),
          // 只是画：读屏已经有上面那一句
          ExcludeSemantics(
            child: SizedBox(
              height: 24,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _BarsPainter(_samples, _tick, down: tone.sel, up: tone.mut, base: tone.track),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.samples, Listenable tick, {required this.down, required this.up, required this.base})
    : super(repaint: tick);

  final SpeedSamples samples;
  final Color down;
  final Color up;
  final Color base;

  @override
  void paint(Canvas canvas, Size size) {
    const n = SpeedSamples.capacity;
    final slot = size.width / n;
    final bar = math.max(1.0, slot - 1.5);
    final peak = samples.peak.toDouble();
    // 底下一条线：没有流量时这一块也不是空的
    canvas.drawRect(Rect.fromLTWH(0, size.height - 1, size.width, 1), Paint()..color = base);
    // 新的在右边：还没攒满一分钟时左边空着
    final offset = n - samples.length;
    final downPaint = Paint()..color = down;
    final upPaint = Paint()..color = up;
    for (var i = 0; i < samples.length; i++) {
      final x = (offset + i) * slot;
      final d = samples.downAt(i) / peak * (size.height - 1);
      final u = samples.upAt(i) / peak * (size.height - 1);
      // 上行窄一些，叠在下行前面：两个都看得见
      if (d > 0) canvas.drawRect(Rect.fromLTWH(x, size.height - 1 - d, bar, d), downPaint);
      if (u > 0) canvas.drawRect(Rect.fromLTWH(x, size.height - 1 - u, math.max(1.0, bar / 2), u), upPaint);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => old.samples != samples || old.down != down || old.up != up;
}
