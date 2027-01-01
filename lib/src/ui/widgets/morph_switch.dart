import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

/// 同一页的两种版式之间换（[stateKey] 变了）时的过渡。
///
/// 只做淡出淡入：旧的淡完了，新的才淡入，不会两份叠着看得见。没有移动、缩放。
///
/// 离场的那一份就是原来的那一份（整份搬过去，不重建）：它的滚动位置和里面的状态都留到淡出为止。
/// 系统关了动画时直接换。途中 [stateKey] 又变了：看得见的那一份从当时的深浅接着往下淡，
/// 再淡入最新的那一种。
///
/// 过渡按「画出来的帧」走，不按墙上的钟走：换版式的那一刻界面线程常常正忙（连接、断开时
/// 要做的事都挤在这一下），一帧隔了几百毫秒才来。按钟走的话这段时间也算数，等画面恢复时
/// 过渡已经走完，人只看到一下跳变。这里每一帧最多只算两帧的时间。
class MorphSwitch extends StatefulWidget {
  const MorphSwitch({super.key, required this.stateKey, required this.child, this.focusNode});

  /// 是哪一种版式。相等就只是普通的重建，不做过渡。
  final Object stateKey;
  final Widget child;

  /// 这一种版式的主要按钮用的焦点节点，每种版式各有一个。换版式时键盘焦点在旧的那一颗上，
  /// 换完就交给新的这一颗；焦点在别处、没有焦点（用鼠标点的）时不动。
  final FocusNode? focusNode;

  @override
  State<MorphSwitch> createState() => _MorphSwitchState();
}

class _MorphSwitchState extends State<MorphSwitch> with TickerProviderStateMixin {
  /// 一帧最多算这么多进度（两帧的时间）。隔得更久才来的一帧也只算这么多：卡住的时间不算数，
  /// 帧率低的时候每一步也不会跨得太大。
  static const _cap = Duration(milliseconds: 32);

  /// 自己数帧来推 [_controller]（见类的说明）。
  late final Ticker _ticker = createTicker(_onTick);
  Duration _lastTick = Duration.zero;

  void _onTick(Duration elapsed) {
    var delta = elapsed - _lastTick;
    _lastTick = elapsed;
    if (delta > _cap) delta = _cap;
    final next = _controller.value + delta.inMicroseconds / Motion.unfold.inMicroseconds;
    if (next >= 1) _ticker.stop();
    _controller.value = next.clamp(0.0, 1.0);
  }

  void _play() {
    _ticker.stop();
    _lastTick = Duration.zero;
    _controller.value = 0;
    _ticker.start();
  }

  late final AnimationController _controller = AnimationController(vsync: this, duration: Motion.unfold)
    ..addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(_finish);
        _handOverFocus();
      }
    });

  /// 新版式淡入、旧版式淡出各用的曲线。曲线对象在控制器上挂着监听：各建一次，一直用到销毁。
  late final CurvedAnimation _fadeInCurve = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.4, 1, curve: Curves.easeOut),
  );
  late final CurvedAnimation _fadeOutCurve = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0, 0.4, curve: Curves.easeIn),
  );
  late final Animation<double> _fadeOut = _fadeOutCurve.drive(
    Animatable<double>.fromCallback((t) => _outgoingFrom * (1 - t)),
  );

  /// 旧版式从多深开始淡出：平时是 1；它自己还没淡入完就又换了，或者还没淡完又换了，从当时的深浅往下淡。
  double _outgoingFrom = 1;

  /// 新版式那一份的钥匙：每换一次版式换一把。离场时旧的那一把跟着旧版式走，元素整份搬过去。
  GlobalKey _incomingKey = GlobalKey();
  GlobalKey? _outgoingKey;

  /// 正在离场的旧版式（过渡期间留着）。
  Widget? _outgoing;

  /// 换版式时焦点在旧版式的主要按钮上，还没交给新版式的那一颗。
  bool _owesFocus = false;

  void _handOverFocus() {
    if (!_owesFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final node = widget.focusNode;
      // 新的那一颗现在不能按（正在断开）：等它能按了、这里再重建时给
      if (!mounted || !_owesFocus || _outgoing != null || node == null || !node.canRequestFocus) return;
      _owesFocus = false;
      // 等的时候人自己把焦点放到了别处：不抢
      final now = FocusManager.instance.primaryFocus;
      if (now == null || now is FocusScopeNode) node.requestFocus();
    });
  }

  void _finish() {
    _outgoing = null;
    _outgoingKey = null;
  }

  @override
  void didUpdateWidget(MorphSwitch old) {
    super.didUpdateWidget(old);
    if (old.stateKey == widget.stateKey) return _handOverFocus();
    if (old.focusNode?.hasPrimaryFocus ?? false) _owesFocus = true;
    _ticker.stop();
    // 新的那一份还没露出来就又换：画面上看得见的仍是正在离场的那一份。留着它接着往下淡，
    // 没露出来的那一份直接撤掉
    final unseen = _outgoing != null && _fadeInCurve.value == 0;
    if (unseen) {
      _outgoingFrom = _fadeOut.value;
    } else {
      _outgoingFrom = _outgoing == null ? 1 : _fadeInCurve.value;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      _finish();
      _incomingKey = GlobalKey();
      return _handOverFocus();
    }
    // 键盘焦点在旧版式里：放掉。旧版式整份搬到不接焦点的那一层下面，已经拿着的焦点不会自己放掉
    final focus = FocusManager.instance.primaryFocus;
    final leaving = _incomingKey.currentContext;
    if (focus != null && leaving != null) {
      var inside = false;
      focus.context?.visitAncestorElements((element) {
        inside = element == leaving;
        return !inside;
      });
      if (inside) focus.unfocus();
    }
    if (!unseen) {
      _outgoing = old.child;
      _outgoingKey = _incomingKey;
    }
    _incomingKey = GlobalKey();
    _play();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _fadeInCurve.dispose();
    _fadeOutCurve.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outgoing = _outgoing;
    final running = outgoing != null;
    final Animation<double> fadeIn = running ? _fadeInCurve : kAlwaysCompleteAnimation;
    // 不在过渡中也是同样的几层：过渡结束时新版式那一份不被重建
    return Stack(
      fit: StackFit.passthrough,
      children: [
        // 新的随后淡入。还看不清的时候不接点击
        AnimatedBuilder(
          animation: fadeIn,
          builder: (context, child) => IgnorePointer(ignoring: fadeIn.value < 0.5, child: child),
          child: FadeTransition(
            opacity: fadeIn,
            child: KeyedSubtree(key: _incomingKey, child: widget.child),
          ),
        ),
        // 旧的不再接点击，也不进读屏；键盘焦点不留在它里面，回车、空格触发不到它的按钮
        if (running)
          Positioned.fill(
            child: IgnorePointer(
              child: ExcludeFocus(
                child: ExcludeSemantics(
                  child: FadeTransition(
                    opacity: _fadeOut,
                    child: KeyedSubtree(key: _outgoingKey, child: outgoing),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
