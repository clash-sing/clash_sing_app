import 'dart:math' as math;

import 'package:clash_sing_app/src/desktop/reduced_motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// 应用的入口用的那一份：框架默认的，加上 [SmoothWheel]。
class DesktopBinding extends WidgetsFlutterBinding with SmoothWheel {}

/// Windows 上滚轮滚一格是走过去的。框架自己是一格一跳，中间没有过渡，密的字（日志、规则）跟不上眼睛。
///
/// 做在事件进来的地方：一格的滚轮事件换成一帧一小步的几个，哪一页、哪个列表都一样，页面自己不用做什么。
/// 触控板走的是另一种事件，不经过这里。macOS 的滚轮由系统加速过，照系统的来。
mixin SmoothWheel on GestureBinding, SchedulerBinding {
  /// 比这小的一步原样通过（高分辨率滚轮、把触控板当滚轮报的旧驱动）：它们自己已经是连续的。
  static const double _notch = 16;

  /// 多快跟上：每秒 40。一格大约 0.1 秒走完九成，0.2 秒以内停下。
  static const double _rate = 40;

  PointerScrollEvent? _event;

  final _resolver = _OneTargetResolver();

  @override
  PointerSignalResolver get pointerSignalResolver => _resolver;

  /// 还剩多少没走，现在走得多快（每秒多少像素）。
  Offset _left = Offset.zero;
  Offset _speed = Offset.zero;

  /// 上一帧的时间；刚起步时是 null。
  Duration? _last;

  /// 按下鼠标、按键都可能换到别的页、别的列表：没走完的一段不再走，不然会滚到新换上来的那一份上。
  void _drop() => _left = _speed = Offset.zero;

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) _drop();
    return false;
  }

  @override
  void handlePointerEvent(PointerEvent event) {
    if (event is PointerDownEvent) _drop();
    if (event is! PointerScrollEvent ||
        defaultTargetPlatform != TargetPlatform.windows ||
        // 系统关了动画：一格直接到位
        ReducedMotion.instance.value ||
        event.scrollDelta.distance < _notch) {
      return super.handlePointerEvent(event);
    }
    final delta = event.scrollDelta;
    // 往回滚：从现在的位置马上往回走，剩下的那一段不走了
    if (_left.dx * delta.dx + _left.dy * delta.dy < 0) {
      _left = Offset.zero;
      _speed = Offset.zero;
    }
    final moving = _event != null;
    // 新的一次滑动，或者鼠标挪到了别处：重新认是哪一个列表
    if (event.position != _event?.position) _resolver.target = null;
    _event = event;
    _left += delta;
    if (!moving) {
      scheduleFrameCallback(_onFrame);
      HardwareKeyboard.instance.addHandler(_onKey);
    }
  }

  void _onFrame(Duration now) {
    final event = _event!;
    final last = _last;
    // 第一帧就走一步：等到第二帧才动的话手感发木
    final t = last == null ? 1 / 60 : math.min((now - last).inMicroseconds / 1e6, 0.1);
    _last = now;
    // 临界阻尼的弹簧：起步、接上下一格时速度都是连续的，不过头
    final fall = math.exp(-_rate * t);
    final b = _left * _rate - _speed;
    final left = (_left + b * t) * fall;
    final done = left.distance < 0.5;
    final step = done ? _left : _left - left;
    if (done) {
      HardwareKeyboard.instance.removeHandler(_onKey);
      _event = null;
      _last = null;
      _left = Offset.zero;
      _speed = Offset.zero;
    } else {
      _speed = left * _rate - b * fall;
      _left = left;
      scheduleFrameCallback(_onFrame);
    }
    _resolver.gliding = true;
    super.handlePointerEvent(
      PointerScrollEvent(
        viewId: event.viewId,
        timeStamp: event.timeStamp,
        kind: event.kind,
        device: event.device,
        position: event.position,
        scrollDelta: step,
        embedderId: event.embedderId,
      ),
    );
    _resolver.gliding = false;
  }
}

/// 一次滑动的每一小步都交给起步时的那一个列表。框架是每个事件各认一次：里面的列表滑到半路到头了，
/// 剩下的几步会接着推外面的；外面的滑着时有别的列表滑到鼠标下面，剩下的几步会被它接走。
class _OneTargetResolver extends PointerSignalResolver {
  /// 现在送的是不是滑动里的一小步。别的事件照框架的来。
  bool gliding = false;

  /// 这一次滑动归谁：第一个应下来的。null 是还没认。
  PointerSignalResolvedCallback? target;

  @override
  void register(PointerSignalEvent event, PointerSignalResolvedCallback callback) {
    if (gliding && callback != (target ??= callback)) return;
    super.register(event, callback);
  }
}
