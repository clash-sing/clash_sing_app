import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:clash_sing_app/src/desktop/frame_front.dart';
import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
import 'package:clash_sing_app/src/desktop/window_frame.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

/// 这个平台上窗口不要系统的标题栏：内容顶到窗口最上面，窗口的顶和界面是同一种底色。
///
/// macOS 的红黄绿三个按钮仍是系统画的；Windows 的三个按钮由 [WindowCaptionBar] 画。
/// Linux 各桌面环境的标题栏差别大，仍用系统的。
bool ownsTitleBar(TargetPlatform platform) =>
    !kIsWeb && (platform == TargetPlatform.windows || platform == TargetPlatform.macOS);

/// 不要系统标题栏的平台（见 [ownsTitleBar]）上，窗口顶上的一条：整条能拖动窗口，双击最大化
/// （macOS 上双击做什么跟系统设置走）。
/// Windows 的最小化、最大化（或还原）、关闭画在它的右边；macOS 的红黄绿三个按钮由系统画在它的
/// 左边，这里只留出位置；全屏时系统收起那三个按钮，这一条也收起，内容铺到屏幕最上面。
/// 别的平台原样返回 [child]。
///
/// 这一条没有自己的底色：透出下面的窗口外框，和侧栏是同一块。
class WindowCaptionBar extends StatefulWidget {
  const WindowCaptionBar({super.key, required this.child});

  final Widget child;

  /// 和 Windows 的标题栏按钮同高。macOS 26 上三个按钮的中心离窗口顶边 16，正好在这一条的正中。
  static const double height = 32;

  /// 顶上这一条收起了（macOS 全屏）：内容面靠着它的圆角和细线也不要了。
  static bool collapsedOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_CaptionScope>()?.collapsed ?? false;

  @override
  State<WindowCaptionBar> createState() => _WindowCaptionBarState();
}

/// 把 [WindowCaptionBar.collapsedOf] 传给下面的页面。
class _CaptionScope extends InheritedWidget {
  const _CaptionScope({required this.collapsed, required super.child});

  final bool collapsed;

  @override
  bool updateShouldNotify(_CaptionScope oldWidget) => collapsed != oldWidget.collapsed;
}

class _WindowCaptionBarState extends State<WindowCaptionBar>
    with DesktopWindowListener, WidgetsBindingObserver {
  bool _maximized = false;

  /// macOS 全屏：那三个按钮收起了。
  bool _fullScreen = false;

  bool get _active => ownsTitleBar(defaultTargetPlatform);

  /// 三个按钮由这里画（macOS 的由系统画）。
  bool get _drawsButtons => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  @override
  void initState() {
    super.initState();
    if (!_active) return;
    DesktopWindow.instance.addListener(this);
    WidgetsBinding.instance.addObserver(this);
    _listening = true;
    _read();
  }

  /// 登记过窗口监听没有：销毁时按它摘，不重新判断平台。
  bool _listening = false;

  @override
  void dispose() {
    if (_listening) {
      DesktopWindow.instance.removeListener(this);
      WidgetsBinding.instance.removeObserver(this);
    }
    super.dispose();
  }

  /// 读窗口现在的样子，返回变了没有。没有窗口（测试里）时保持原样。
  bool _read() {
    final bool maximized, fullScreen;
    try {
      maximized = DesktopWindow.instance.isMaximized;
      // Windows 的三个按钮画在这一条里，不收
      fullScreen = !_drawsButtons && DesktopWindow.instance.isFullScreen;
    } catch (_) {
      return false;
    }
    if (maximized == _maximized && fullScreen == _fullScreen) return false;
    _maximized = maximized;
    _fullScreen = fullScreen;
    return true;
  }

  void _sync() {
    if (mounted && _read()) setState(() {});
  }

  /// 开着几层对话框，和变暗、变亮的快慢：跟着框架给后面的界面压暗的那一条曲线
  /// （[ModalRoute.barrierCurve]，收起时倒着走），两边每一帧一样暗。
  int _dimmed = DesktopDialogRoute.open.value;
  Curve _dimCurve = Curves.ease;

  /// 窗口在不在前台。不在前台时右边三个按钮变淡，和系统画的窗口一样。
  bool _focused = true;

  @override
  void onWindowFocus() {
    if (mounted && !_focused) setState(() => _focused = true);
  }

  @override
  void onWindowBlur() {
    if (mounted && _focused) setState(() => _focused = false);
  }

  @override
  void onWindowMaximize() => _sync();

  @override
  void onWindowUnmaximize() => _sync();

  @override
  void onWindowFullScreenChanged() => _sync();

  /// macOS 进出全屏时先把窗口换成新的大小，拍下画面，再放动画；上面那个事件要等动画放完才来。
  /// 拍下的画面要和放完以后一样，否则放完时会跳一下：换大小后的第一帧就换好，这里不加过渡。
  @override
  void didChangeMetrics() {
    if (!_drawsButtons) _sync();
  }

  void _run(VoidCallback action) {
    try {
      action();
    } catch (_) {
      // 没有窗口（测试里）：不做
    }
  }

  /// 这三颗按钮本身没有读屏名称：包一层，读成一个带名称的按钮。
  /// 按钮画在窗口的外框上，画深的还是白的看它身后的外框：深蓝沿着顶条过来，三个按钮一个接一个换。
  Widget _named(
    String? label,
    VoidCallback onPressed,
    Widget Function(VoidCallback onPressed, Brightness brightness) build,
  ) => Semantics(
    container: true,
    button: true,
    label: label,
    onTap: onPressed,
    excludeSemantics: true,
    child: OnWindowFrame(
      child: Builder(
        builder: (context) =>
            build(onPressed, ThemeData.estimateBrightnessForColor(DesktopTone.of(context).frame.page)),
      ),
    ),
  );


  @override
  Widget build(BuildContext context) {
    if (!_active) return widget.child;
    // 对话框开着时后面的界面是压暗的：这一条在导航器外面，自己跟着压暗，不留一道分界
    final strip = ValueListenableBuilder<int>(
      valueListenable: DesktopDialogRoute.open,
      builder: (context, open, child) {
        final scrim = DesktopDialogRoute.scrimOf(context);
        if (open != _dimmed) {
          _dimCurve = open > _dimmed ? Curves.ease : Curves.ease.flipped;
          _dimmed = open;
        }
        return AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
          curve: _dimCurve,
          foregroundDecoration: BoxDecoration(
            // 叠了几层就压暗几层（对话框里再弹确认框时，后面的界面被压暗了两次）
            color: scrim.withValues(alpha: 1 - math.pow(1 - scrim.a, open.clamp(0, 4)).toDouble()),
          ),
          child: child,
        );
      },
      child: SizedBox(
        key: const ValueKey('window-caption'),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Windows 右键：系统的窗口菜单（还原、移动、大小、最小化、最大化、关闭）。标题栏是自己画的，
            // 不接的话这个菜单就没有入口
            Expanded(
              child: GestureDetector(
                key: const ValueKey('window-caption-drag'),
                behavior: HitTestBehavior.translucent,
                onSecondaryTapUp: _drawsButtons
                    ? (details) => _run(() => DesktopWindow.instance.showSystemMenu(details.globalPosition))
                    : null,
                // Window 实现 ffi.Finalizable，CFE FFI 变换会向构造函数注入函数体，Debug/test 下不可用 const 调用
                // ignore: prefer_const_constructors
                child: DragToMoveArea(
                  child: _drawsButtons ? const SizedBox.expand() : const _SystemButtonsTone(),
                ),
              ),
            ),
            if (_drawsButtons) _buttons(context),
          ],
        ),
      ),
    );
    return Column(
      children: [
        // 收起时留一个空的占住位置：下面的页面不换位置，填到一半的内容和滚到哪里都不丢
        if (_fullScreen) const SizedBox.shrink() else SizedBox(height: WindowCaptionBar.height, child: strip),
        Expanded(child: _CaptionScope(collapsed: _fullScreen, child: widget.child)),
      ],
    );
  }

  Widget _buttons(BuildContext context) {
    final l10n = Localizations.of<S>(context, S);
    // 窗口不在前台：三个按钮变淡（系统画的窗口也这样）
    return AnimatedOpacity(
      opacity: _focused ? 1 : 0.45,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : Motion.fade,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _named(
            l10n?.windowMinimize,
            () => _run(DesktopWindow.instance.minimize),
            (onPressed, brightness) => WindowCaptionButton.minimize(brightness: brightness, onPressed: onPressed),
          ),
          if (_maximized)
            _named(
              l10n?.windowRestore,
              () => _run(DesktopWindow.instance.unmaximize),
              (onPressed, brightness) => WindowCaptionButton.unmaximize(brightness: brightness, onPressed: onPressed),
            )
          else
            _named(
              l10n?.windowMaximize,
              () => _run(DesktopWindow.instance.maximize),
              (onPressed, brightness) => WindowCaptionButton.maximize(brightness: brightness, onPressed: onPressed),
            ),
          _named(
            l10n?.windowClose,
            () => _run(DesktopWindow.instance.requestClose),
            (onPressed, brightness) => WindowCaptionButton.close(brightness: brightness, onPressed: onPressed),
          ),
        ],
      ),
    );
  }
}

/// macOS：左边那三个按钮由系统画，窗口不在前台时画成灰的，深灰还是浅灰看标题栏算深色还是浅色。
/// 外框的深浅和主题不总是一样（浅色主题连上后是深蓝），所以把按钮身后这一块的深浅告诉系统。
class _SystemButtonsTone extends StatelessWidget {
  const _SystemButtonsTone();

  /// 三个按钮占的宽。
  static const double _width = 76;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: SizedBox(
      width: _width,
      height: double.infinity,
      child: OnWindowFrame(
        child: Builder(
          builder: (context) {
            final frame = DesktopTone.of(context).frame.page;
            unawaited(
              MacDesktopChannel.instance.setTitleBarDark(
                ThemeData.estimateBrightnessForColor(frame) == Brightness.dark,
              ),
            );
            return const SizedBox.expand();
          },
        ),
      ),
    ),
  );
}
