import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/frame_front.dart';
import 'package:clash_sing_app/src/desktop/desktop_look.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台：整个窗口最底下的一层，窗口的外框（颜色见 [WindowFrame]）。点连接时深蓝从窗口下边
/// 升到开关那一行，停住等结果；连上时接着往上，过了侧栏顶上再沿着顶条往右；断开、没连上时原路退回去。
///
/// 它包在窗口的顶条和所有页面外面：顶条在导航器外面，画在页面里的底色盖不到它。侧栏多宽、
/// 连到哪一步由主框架的 [WindowWashSource] 告诉它。内容面是盖在这一层上面的一张纸，不跟着铺。
///
/// 每一步只重画这一层自己；画在外框上的字和按钮按 [FrameFront] 换颜色。
class WindowWash extends StatefulWidget {
  const WindowWash({super.key, required this.child});

  final Widget child;

  @override
  State<WindowWash> createState() => _WindowWashState();
}

class _WindowWashState extends State<WindowWash> with SingleTickerProviderStateMixin {
  /// 一帧最多算这么多进度（两帧的时间）。连上的那一刻界面线程常常正忙，隔了几百毫秒才来一帧；
  /// 按钟走的话铺开会被整段吃掉，人只看到一下跳变。
  static const _cap = Duration(milliseconds: 32);

  /// 剩下的路很短时也至少走这么久。
  static const _shortest = Duration(milliseconds: 160);

  /// 退回去的曲线。
  static const _back = Cubic(0.4, 0, 0.3, 1);

  late final Ticker _ticker = createTicker(_onTick);
  late final _front = FrameFront(() => context.findRenderObject()! as RenderBox);
  Duration _lastTick = Duration.zero;
  Duration _length = Duration.zero;
  Curve _curve = Curves.linear;
  double _t = 0;
  double _from = 0;
  double _to = 0;
  ConnectionPhase? _phase;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _front.window = MediaQuery.sizeOf(context);
  }

  void _onTick(Duration elapsed) {
    var delta = elapsed - _lastTick;
    _lastTick = elapsed;
    if (delta > _cap) delta = _cap;
    _t = math.min(1, _t + delta.inMicroseconds / _length.inMicroseconds);
    if (_t >= 1) {
      _ticker.stop();
      _front.move(_to);
    } else {
      _front.move(_from + (math.min(_to, _front.end) - _from) * _curve.transform(_t));
    }
  }

  void _drive(ConnectionPhase phase, Offset origin, double sidebar) {
    _front.place(origin, sidebar);
    final first = _phase == null;
    final last = _phase;
    _phase = phase;
    if (last == phase) return;
    final to = switch (phase) {
      ConnectionPhase.connected => double.infinity,
      ConnectionPhase.connecting => FrameFront.wait,
      _ => 0.0,
    };
    // 要去的还是同一个地方（正在断开 → 断开了）：接着走，不重新起步
    if (!first && to == _to) return;
    _to = to;
    _ticker.stop();
    // 打开窗口时已经连着、系统关了动画：直接是最后的样子
    if (first || MediaQuery.disableAnimationsOf(context)) {
      // 现在正在建部件，这一帧画完再告诉它们
      _front.settle(to);
      return;
    }
    const wait = FrameFront.wait;
    final end = _front.end;
    final from = _from = math.min(_front.y, end);
    // 整段多长、走多久：只剩一部分路时，时间按比例短
    final (full, ms, curve) = switch (phase) {
      ConnectionPhase.connected => (end - wait, 620, const Cubic(0.35, 0.05, 0.3, 1)),
      // 断开到一半又点连接：往回退到开关那一行
      ConnectionPhase.connecting when from > wait => (end, 360, _back),
      ConnectionPhase.connecting => (wait, 220, const Cubic(0.2, 0, 0, 1)),
      ConnectionPhase.failed => (wait, 180, _back),
      _ => (end, 360, _back),
    };
    final part = math.min(1.0, (math.min(to, end) - from).abs() / full);
    final length = Duration(microseconds: (ms * 1000 * part).round());
    _length = length < _shortest ? _shortest : length;
    _curve = curve;
    _t = 0;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _front.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FrameFrontScope(
    front: _front,
    child: Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(painter: _WashPainter(front: _front, brightness: Theme.of(context).brightness)),
        ),
        widget.child,
      ],
    ),
  );
}

/// 主框架用它告诉 [WindowWash]：连到哪一步、开关在哪、侧栏多宽。外面没有 [WindowWash] 时什么都不做。
class WindowWashSource extends StatefulWidget {
  const WindowWashSource({
    super.key,
    required this.phase,
    required this.origin,
    required this.sidebar,
    required this.child,
  });

  final ConnectionPhase phase;

  /// 开关中心离窗口右边和下边的距离：连上以后外框在那里略亮。
  final Offset origin;

  /// 侧栏多宽。
  final double sidebar;
  final Widget child;

  @override
  State<WindowWashSource> createState() => _WindowWashSourceState();
}

class _WindowWashSourceState extends State<WindowWashSource> {
  void _send() =>
      context.findAncestorStateOfType<_WindowWashState>()?._drive(widget.phase, widget.origin, widget.sidebar);

  @override
  void initState() {
    super.initState();
    _send();
  }

  @override
  void didUpdateWidget(WindowWashSource old) {
    super.didUpdateWidget(old);
    _send();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 外框的底色。没连上的那一种铺满窗口，连上的那一种按前沿盖在上面。
class _WashPainter extends CustomPainter {
  _WashPainter({required this.front, required this.brightness}) : super(repaint: front);

  final FrameFront front;
  final Brightness brightness;

  /// 顶条连同内容面切出来的圆角有多高：再往下都被内容面盖着。
  static const double _strip = WindowCaptionBar.height + DesktopLook.sheetRadius + 2;

  @override
  void paint(Canvas canvas, Size size) {
    final window = Offset.zero & size;
    final center = Offset(size.width - front.origin.dx, size.height - front.origin.dy);
    Paint frame({required bool connected}) =>
        Paint()
          ..shader = WindowFrame.shader(brightness, connected: connected, window: window, center: center);
    if (front.y.isInfinite) {
      canvas.drawRect(window, frame(connected: true));
      return;
    }
    canvas.drawRect(window, frame(connected: false));
    if (front.y <= 0) return;
    final on = frame(connected: true);

    /// [slant]：往右一个像素，离前沿远多少。
    void part(Rect area, double slant) {
      canvas.save();
      // 不做抗锯齿：每个像素只归一边。做的话分界线落在半个像素上时两边各盖一半，中间透出一条细线
      canvas.clipRect(area, doAntiAlias: false);
      canvas.saveLayer(area, Paint());
      canvas.drawRect(area, on);
      canvas.drawRect(
        area,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = FrameFront.rise(
            Offset(area.left, size.height),
            front.y - front.depth,
            front.y,
            const Color(0xFF000000),
            const Color(0x00000000),
            slant: slant,
          ),
      );
      canvas.restore();
      canvas.restore();
    }

    final edge = math.min(front.sidebar, size.width);
    part(Rect.fromLTRB(0, 0, edge, size.height), 0);
    if (front.y > size.height - _strip) {
      part(Rect.fromLTRB(edge, 0, size.width, math.min(_strip, size.height)), FrameFront.slant);
    }
  }

  @override
  bool shouldRepaint(_WashPainter old) => old.brightness != brightness || old.front != front;
}
