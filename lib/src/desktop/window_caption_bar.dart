import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

/// 这个平台上窗口不要系统的标题栏：内容顶到窗口最上面，窗口的顶和界面是同一种底色。
///
/// macOS 的红黄绿三个按钮仍是系统画的；Windows 的三个按钮由 [WindowCaptionBar] 画。
/// Linux 各桌面环境的标题栏差别大，仍用系统的。
bool ownsTitleBar(TargetPlatform platform) =>
    !kIsWeb && (platform == TargetPlatform.windows || platform == TargetPlatform.macOS);

/// Windows：窗口顶上的一条。右边是最小化、最大化（或还原）、关闭，其余整条能拖动窗口，
/// 双击最大化。别的平台原样返回 [child]。
///
/// 这一条没有自己的底色：透出下面的界面底色，窗口的顶和界面之间没有色差。
class WindowCaptionBar extends StatefulWidget {
  const WindowCaptionBar({super.key, required this.child});

  final Widget child;

  /// 和系统标题栏按钮同高。
  static const double height = 32;

  @override
  State<WindowCaptionBar> createState() => _WindowCaptionBarState();
}

class _WindowCaptionBarState extends State<WindowCaptionBar> with WindowListener {
  bool _maximized = false;

  bool get _active => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  @override
  void initState() {
    super.initState();
    if (!_active) return;
    windowManager.addListener(this);
    _sync();
  }

  @override
  void dispose() {
    if (_active) windowManager.removeListener(this);
    super.dispose();
  }

  Future<void> _sync() async {
    try {
      final value = await windowManager.isMaximized();
      if (mounted && value != _maximized) setState(() => _maximized = value);
    } catch (_) {
      // 没有窗口（测试里）：保持原样
    }
  }

  @override
  void onWindowMaximize() => _sync();

  @override
  void onWindowUnmaximize() => _sync();

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // 没有窗口（测试里）：不做
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_active) return widget.child;
    final brightness = Theme.of(context).brightness;
    return Column(
      children: [
        SizedBox(
          key: const ValueKey('window-caption'),
          height: WindowCaptionBar.height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Expanded(child: DragToMoveArea(child: SizedBox.expand())),
              WindowCaptionButton.minimize(brightness: brightness, onPressed: () => _run(windowManager.minimize)),
              if (_maximized)
                WindowCaptionButton.unmaximize(brightness: brightness, onPressed: () => _run(windowManager.unmaximize))
              else
                WindowCaptionButton.maximize(brightness: brightness, onPressed: () => _run(windowManager.maximize)),
              WindowCaptionButton.close(brightness: brightness, onPressed: () => _run(windowManager.close)),
            ],
          ),
        ),
        Expanded(child: widget.child),
      ],
    );
  }
}
