import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台：整个窗口最底下的一层，窗口的外框（颜色见 [WindowFrame]）。连上时深蓝从连接开关
/// 铺满窗口，断开时收回去。正在连接时开关四周亮着一圈，连上时那一圈先变成深蓝，同时往外铺。
///
/// 它包在窗口的顶条和所有页面外面：顶条在导航器外面，画在页面里的底色盖不到它。开关在哪、
/// 连到哪一步由主框架的 [WindowWashSource] 告诉它。内容面是盖在这一层上面的一张纸，不跟着铺，
/// 颜色随主题渐变。
///
/// 每一步只重画这一层自己，不重建任何部件。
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

  late final Ticker _ticker = createTicker(_onTick);
  final _wash = _Wash();
  Duration _lastTick = Duration.zero;
  Duration _length = Duration.zero;
  Curve _curve = Curves.linear;
  double _t = 0;
  ConnectionPhase? _phase;

  void _onTick(Duration elapsed) {
    var delta = elapsed - _lastTick;
    _lastTick = elapsed;
    if (delta > _cap) delta = _cap;
    _t = math.min(1, _t + delta.inMicroseconds / _length.inMicroseconds);
    if (_t >= 1) _ticker.stop();
    _wash.advance(_curve.transform(_t), _t);
  }

  void _drive(ConnectionPhase phase, Offset origin, double halo) {
    _wash.origin = origin;
    final first = _phase == null;
    final from = _phase;
    _phase = phase;
    if (from == phase) return;
    final target = switch (phase) {
      ConnectionPhase.connected => _Extent.window,
      ConnectionPhase.connecting => _Extent.halo(halo),
      _ => _Extent.none,
    };
    _ticker.stop();
    // 打开窗口时已经连着：直接是铺满的样子
    if (first) {
      _wash.settle(target);
      return;
    }
    final still = MediaQuery.disableAnimationsOf(context);
    final (length, curve) = switch (phase) {
      _ when still => (Motion.fade, Curves.linear),
      // 平稳起步：一上来就冲得很远的话，一两帧就盖过侧栏，看不出是从开关铺开的
      ConnectionPhase.connected => (Motion.washIn, Motion.slide),
      ConnectionPhase.connecting => (Motion.halo, Motion.arrive),
      // 起步比 [Motion.slide] 缓：侧栏上的字正从白变深，深蓝先撤走的话，有几帧是白字在浅底上
      _ => (Motion.washOut, Curves.easeInOut),
    };
    _length = length;
    _curve = curve;
    _wash.begin(target, fade: still);
    _t = 0;
    _lastTick = Duration.zero;
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _wash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _WashPainter(wash: _wash, brightness: brightness),
          ),
        ),
        widget.child,
      ],
    );
  }
}

/// 主框架用它告诉 [WindowWash]：连到哪一步、开关在哪。外面没有 [WindowWash] 时什么都不做。
class WindowWashSource extends StatefulWidget {
  const WindowWashSource({
    super.key,
    required this.phase,
    required this.origin,
    required this.halo,
    required this.child,
  });

  final ConnectionPhase phase;

  /// 开关中心离窗口右边和下边的距离。
  final Offset origin;

  /// 连接中那一圈的半径。
  final double halo;
  final Widget child;

  @override
  State<WindowWashSource> createState() => _WindowWashSourceState();
}

class _WindowWashSourceState extends State<WindowWashSource> {
  void _send() => context.findAncestorStateOfType<_WindowWashState>()?._drive(widget.phase, widget.origin, widget.halo);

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

/// 圆铺到多大：没有、开关四周一圈、整个窗口。窗口的那一种画的时候按当时的大小算。
class _Extent {
  const _Extent._(this._radius);
  const _Extent.halo(double radius) : this._(radius);

  static const none = _Extent._(0);
  static const window = _Extent._(double.infinity);

  final double _radius;

  double radius(double full) => math.min(_radius, full);
}

class _Wash extends ChangeNotifier {
  Offset _origin = Offset.zero;
  _Extent _from = _Extent.none;
  _Extent _to = _Extent.none;
  double _progress = 1;
  bool _fade = false;

  /// 上一次画的半径：中途改了方向，从这里接着走。
  double _painted = 0;

  set origin(Offset value) {
    if (value == _origin) return;
    _origin = value;
    notifyListeners();
  }

  /// 圆里的颜色：0 是正在连接时的那一圈，1 是连上以后的深蓝。
  double _tint = 1;
  double _tintFrom = 1;
  double _tintTo = 1;

  /// 换颜色只用前面这一段时间：圆铺到导航项以前已经是深蓝。
  static const _tintShare = 0.15;

  /// [progress] 是圆铺开的进度，[time] 是时间走了几成。
  void advance(double progress, double time) {
    _progress = progress;
    _tint = _tintFrom + (_tintTo - _tintFrom) * math.min(1, time / _tintShare);
    notifyListeners();
  }

  void settle(_Extent target) {
    _from = _to = target;
    _tintFrom = _tintTo = target == _Extent.window ? 1 : 0;
    advance(1, 1);
  }

  void begin(_Extent target, {required bool fade}) {
    _from = _progress < 1 && !_fade ? _Extent.halo(_painted) : _to;
    _to = target;
    _fade = fade;
    // 收回去时颜色不变。从没有圆开始时一上来就是要去的那个颜色
    _tintTo = target == _Extent.none ? _tint : (target == _Extent.window ? 1 : 0);
    _tintFrom = _from == _Extent.none ? _tintTo : _tint;
    advance(0, 0);
  }
}

class _WashPainter extends CustomPainter {
  _WashPainter({required this.wash, required this.brightness}) : super(repaint: wash);

  final _Wash wash;
  final Brightness brightness;

  @override
  void paint(Canvas canvas, Size size) {
    final window = Offset.zero & size;
    final center = Offset(size.width - wash._origin.dx, size.height - wash._origin.dy);
    final full = [
      window.topLeft,
      window.topRight,
      window.bottomLeft,
      window.bottomRight,
    ].map((corner) => (corner - center).distance).reduce(math.max);
    final t = wash._progress;
    Paint frame({required bool connected}) =>
        Paint()
          ..shader = WindowFrame.shader(
            brightness,
            connected: connected,
            window: window,
            center: center,
            tint: wash._fade ? 1 : wash._tint,
          );
    if (wash._fade) {
      // 系统关了动画：整窗一起渐变，不画圆
      double lit(_Extent e) => e == _Extent.window ? 1 : 0;
      final alpha = lit(wash._from) + (lit(wash._to) - lit(wash._from)) * t;
      canvas.drawRect(window, frame(connected: false));
      if (alpha > 0) {
        canvas.drawRect(window, frame(connected: true)..color = const Color(0xFF000000).withValues(alpha: alpha));
      }
      return;
    }
    canvas.drawRect(window, frame(connected: false));
    final from = wash._from.radius(full);
    final radius = wash._painted = from + (wash._to.radius(full) - from) * t;
    if (radius > 0) canvas.drawCircle(center, radius, frame(connected: true));
  }

  @override
  bool shouldRepaint(_WashPainter old) => old.brightness != brightness || old.wash != wash;
}
