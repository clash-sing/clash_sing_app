import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// 竖着滚的一块：下面还有内容时下沿渐隐，看得出还能往下滚；滚到底就不渐隐。
///
/// 给不常显示滚动条的地方用（对话框里的表单；Mac 上的几张表和小对话框，见 [onMac]）：内容被下面的按钮栏一刀切掉时，
/// 看不出下面还有东西。
///
/// 用键盘走到里面时不渐隐：焦点所在的那一行贴着下沿，渐隐会把它的焦点框淡掉。
class BottomFade extends StatefulWidget {
  const BottomFade({super.key, required this.child, this.extent = 24});

  /// 只在 Mac 上渐隐：那里的滚动条平时不出现（照系统设置），别的平台有一直画着的滚动条。
  static Widget onMac({required Widget child}) =>
      defaultTargetPlatform == TargetPlatform.macOS ? BottomFade(child: child) : child;

  /// 里面要有一个竖向的可滚动组件。
  final Widget child;

  /// 渐隐的那一段有多高。
  final double extent;

  @override
  State<BottomFade> createState() => _BottomFadeState();
}

class _BottomFadeState extends State<BottomFade> {
  bool _fade = false;

  /// 焦点是用键盘走进来的。
  bool _byKeyboard = false;

  static final _moveKeys = {
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.tab,
  };

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    if (!mounted) return;
    final focused = FocusManager.instance.primaryFocus?.context;
    final byKeyboard =
        focused != null &&
        focused.mounted &&
        focused.findAncestorStateOfType<_BottomFadeState>() == this &&
        HardwareKeyboard.instance.logicalKeysPressed.any(_moveKeys.contains);
    if (byKeyboard != _byKeyboard) setState(() => _byKeyboard = byKeyboard);
  }

  final _childKey = GlobalKey();

  void _update(ScrollMetrics metrics) {
    if (metrics.axis != Axis.vertical) return;
    final more = metrics.pixels < metrics.maxScrollExtent - 2;
    if (more == _fade) return;
    // 可能正在排版：等这一帧结束再重建
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && more != _fade) setState(() => _fade = more);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    // 加上、去掉遮罩时里面的可滚动组件要是同一个（带着它的滚动位置），所以用 GlobalKey 挂着
    final listened = NotificationListener<ScrollMetricsNotification>(
      key: _childKey,
      onNotification: (n) {
        _update(n.metrics);
        return false;
      },
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) {
          _update(n.metrics);
          return false;
        },
        child: widget.child,
      ),
    );
    if (!_fade || _byKeyboard) return listened;
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) {
        final edge = (widget.extent / rect.height).clamp(0.0, 0.5);
        return LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: const [Colors.black, Colors.black, Colors.transparent],
          stops: [0, 1 - edge, 1],
        ).createShader(rect);
      },
      child: listened,
    );
  }
}
