import 'dart:async' show unawaited;
import 'dart:ffi' hide Size;
import 'dart:io' as io;
import 'dart:ui' show AppExitType, Offset, PlatformDispatcher, Rect, Size;

import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
import 'package:ffi/ffi.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show ServicesBinding;
import 'package:window_manager/window_manager.dart';

/// 桌面主窗口生命周期事件。
enum DesktopWindowEvent {
  closeRequested,
  focused,
  blurred,
  maximized,
  unmaximized,
  fullScreenChanged,
  moved,
  resized,
  shown,
}

typedef DesktopWindowEventCallback = void Function(DesktopWindowEvent event);

/// 桌面窗口事件监听 mixin，供 [_MyAppState]、[WindowCaptionBar] 等订阅。
mixin DesktopWindowListener {
  void onWindowClose() {}
  void onWindowFocus() {}
  void onWindowBlur() {}
  void onWindowMaximize() {}
  void onWindowUnmaximize() {}

  /// 进了或者退了全屏；macOS 上要等系统动画放完才来。
  void onWindowFullScreenChanged() {}
  void onWindowMoved() {}
  void onWindowResized() {}
  void onWindowShown() {}
}

/// 桌面窗口底层平台操作抽象，便于单测注入替身（同 `ExitProxyApplier` / `AutoStartApplier` 思路）。
abstract class DesktopWindowAdapter {
  bool get isMaximized;
  bool get isMinimized;
  bool get isFullScreen;
  bool get isVisible;
  bool get isFocused;
  Rect get bounds;
  double get devicePixelRatio;

  void attach(DesktopWindowEventCallback onEvent);
  void detach();

  void configure({
    required Size size,
    required Size minimumSize,
    required String title,
    required TitleBarStyle titleBarStyle,
    Offset? position,
  });

  void setPreventClose(bool prevent);
  void show();
  void focus();
  void hide();
  void minimize();
  void maximize();
  void unmaximize();
  void requestClose();
  void destroy();
  void showSystemMenu(Offset contentPosition);
}

/// 桌面主窗口管理服务：封装 `window_manager 0.7+` 的 `nativeapi` `Window` API。
///
/// - 生产环境通过单例 [instance] 操作当前应用主窗口；
/// - 单测/组件测试可通过 [debugAdapter] 注入替身，避免依赖真实原生窗口句柄。
class DesktopWindow {
  DesktopWindow._();

  static final DesktopWindow instance = DesktopWindow._();

  final ObserverList<DesktopWindowListener> _listeners = ObserverList<DesktopWindowListener>();
  List<DesktopWindowListener> _snapshot = const [];

  final DesktopWindowAdapter _nativeAdapter = _NativeDesktopWindowAdapter();
  DesktopWindowAdapter? _debugAdapter;
  bool _attached = false;
  bool _preventClose = false;

  DesktopWindowAdapter get _adapter => _debugAdapter ?? _nativeAdapter;

  /// 仅供测试注入窗口替身；置 `null` 恢复默认原生实现。
  @visibleForTesting
  set debugAdapter(DesktopWindowAdapter? adapter) {
    if (_attached) {
      _adapter.detach();
      _attached = false;
    }
    _debugAdapter = adapter;
    if (_listeners.isNotEmpty || _preventClose) {
      _ensureAttached();
      _adapter.setPreventClose(_preventClose);
    }
  }

  /// 当前已注册的监听者快照（测试断言用）。
  @visibleForTesting
  List<DesktopWindowListener> get listeners => List<DesktopWindowListener>.unmodifiable(_snapshot);

  bool get isMaximized => _adapter.isMaximized;
  bool get isMinimized => _adapter.isMinimized;
  bool get isFullScreen => _adapter.isFullScreen;
  bool get isVisible => _adapter.isVisible;
  bool get isFocused => _adapter.isFocused;
  Rect get bounds => _adapter.bounds;
  double get devicePixelRatio => _adapter.devicePixelRatio;

  void addListener(DesktopWindowListener listener) {
    _listeners.add(listener);
    _snapshot = List<DesktopWindowListener>.of(_listeners);
    _ensureAttached();
  }

  void removeListener(DesktopWindowListener listener) {
    _listeners.remove(listener);
    _snapshot = List<DesktopWindowListener>.of(_listeners);
    if (_listeners.isEmpty && !_preventClose && _attached) {
      _adapter.detach();
      _attached = false;
    }
  }

  void setPreventClose(bool prevent) {
    _preventClose = prevent;
    if (prevent) {
      _ensureAttached();
    }
    _adapter.setPreventClose(prevent);
    if (!prevent && _listeners.isEmpty && _attached) {
      _adapter.detach();
      _attached = false;
    }
  }

  void configure({
    required Size size,
    required Size minimumSize,
    required String title,
    required TitleBarStyle titleBarStyle,
    Offset? position,
  }) {
    _adapter.configure(
      size: size,
      minimumSize: minimumSize,
      title: title,
      titleBarStyle: titleBarStyle,
      position: position,
    );
  }

  void show() => _adapter.show();
  void focus() => _adapter.focus();
  void hide() => _adapter.hide();
  void minimize() => _adapter.minimize();
  void maximize() => _adapter.maximize();
  void unmaximize() => _adapter.unmaximize();
  void requestClose() => _adapter.requestClose();
  void destroy() => _adapter.destroy();
  void showSystemMenu(Offset contentPosition) => _adapter.showSystemMenu(contentPosition);

  void _ensureAttached() {
    if (_attached) return;
    _adapter.attach(_dispatch);
    _attached = true;
  }

  void _dispatch(DesktopWindowEvent event) {
    for (final listener in _snapshot) {
      if (!_listeners.contains(listener)) continue;
      switch (event) {
        case DesktopWindowEvent.closeRequested:
          listener.onWindowClose();
        case DesktopWindowEvent.focused:
          listener.onWindowFocus();
        case DesktopWindowEvent.blurred:
          listener.onWindowBlur();
        case DesktopWindowEvent.maximized:
          listener.onWindowMaximize();
        case DesktopWindowEvent.unmaximized:
          listener.onWindowUnmaximize();
        case DesktopWindowEvent.fullScreenChanged:
          listener.onWindowFullScreenChanged();
        case DesktopWindowEvent.moved:
          listener.onWindowMoved();
        case DesktopWindowEvent.resized:
          listener.onWindowResized();
        case DesktopWindowEvent.shown:
          listener.onWindowShown();
      }
    }
  }
}

/// 基于 `window_manager 0.7+` (`nativeapi`) 的真实平台实现。
class _NativeDesktopWindowAdapter implements DesktopWindowAdapter {
  Window? _window;
  ListenerId? _nativeListenerId;
  DesktopWindowEventCallback? _onEvent;

  bool _preventClose = false;
  bool _destroying = false;
  bool _wasMaximized = false;
  bool _wasMinimized = false;
  bool _wasHidden = false;

  T? _tryNative<T>(T Function() body) {
    try {
      return body();
    } on ArgumentError {
      return null;
    } on UnsupportedError {
      return null;
    }
  }

  Window? get _target {
    final cached = _window;
    if (cached != null) return cached;
    final resolved = _tryNative<Window?>(
      () =>
          WindowManager.instance.getCurrent() ??
          _findHiddenWindowOnWindows() ??
          _findHiddenWindowOnMacOS(),
    );
    if (resolved != null) {
      _window = resolved;
      if (_onEvent != null || _preventClose) {
        _wireNativeEvents();
      }
    }
    return resolved;
  }

  @override
  bool get isMaximized => _tryNative<bool?>(() => _target?.isMaximized) ?? false;

  @override
  bool get isMinimized => _tryNative<bool?>(() => _target?.isMinimized) ?? false;

  @override
  bool get isFullScreen => _tryNative<bool?>(() => _target?.isFullScreen) ?? false;

  @override
  bool get isVisible => _tryNative<bool?>(() => _target?.isVisible) ?? false;

  @override
  bool get isFocused => _tryNative<bool?>(() => _target?.isFocused) ?? false;

  @override
  Rect get bounds => _tryNative<Rect?>(() => _target?.bounds.toRect()) ?? Rect.zero;

  @override
  double get devicePixelRatio {
    final views = PlatformDispatcher.instance.views;
    return views.isEmpty ? 1.0 : views.first.devicePixelRatio;
  }

  @override
  void attach(DesktopWindowEventCallback onEvent) {
    _onEvent = onEvent;
    _wireNativeEvents();
  }

  @override
  void detach() {
    _onEvent = null;
    if (!_preventClose) {
      _unwireNativeEvents();
    }
  }

  @override
  void setPreventClose(bool prevent) {
    _preventClose = prevent;
    if (prevent) {
      _wireNativeEvents();
    } else if (_onEvent == null) {
      _unwireNativeEvents();
    }
  }

  @override
  void configure({
    required Size size,
    required Size minimumSize,
    required String title,
    required TitleBarStyle titleBarStyle,
    Offset? position,
  }) {
    _tryNative(() {
      final window = _target;
      if (window == null) return;
      final wasFrameless = window.isFrameless;
      window.titleBarStyle = titleBarStyle;
      window.isWindowControlButtonsVisible = true;
      if (io.Platform.isMacOS && wasFrameless) window.hasShadow = true;

      if (window.isFullScreen) window.isFullScreen = false;
      if (window.isMaximized) window.unmaximize();
      if (window.isMinimized) window.restore();

      window.minimumSize = minimumSize.toNative();
      window.title = title;
      if (position != null) {
        window.bounds = (position & size).toNative();
      } else {
        window.setSize(size.toNative(), false);
      }
      _wasHidden = !window.isVisible;
    });
  }

  @override
  void show() {
    _tryNative(() {
      final window = _target;
      if (window == null) return;
      final wasVisible = window.isVisible;
      if (window.isMinimized) {
        window.restore();
      }
      window.show();
      if (io.Platform.isMacOS) {
        unawaited(MacDesktopChannel.instance.showWindow());
      }
      if (window.isVisible) {
        _wasHidden = false;
        if (!wasVisible) {
          _onEvent?.call(DesktopWindowEvent.shown);
        }
      }
    });
  }

  @override
  void focus() {
    _tryNative(() => _target?.focus());
  }

  @override
  void hide() {
    _tryNative(() {
      final window = _target;
      if (window == null) return;
      window.hide();
      _wasHidden = true;
    });
  }

  @override
  void minimize() {
    _tryNative(() => _target?.minimize());
  }

  @override
  void maximize() {
    _tryNative(() => _target?.maximize());
  }

  @override
  void unmaximize() {
    _tryNative(() {
      final window = _target;
      if (window == null) return;
      if (window.isMaximizedVertically) window.setMaximizedVertically(false);
      window.unmaximize();
    });
  }

  @override
  void requestClose() {
    _tryNative(() {
      final window = _target;
      if (window == null) return;
      if (Window.isCloseSupported()) {
        _wireNativeEvents();
        window.close();
      }
    });
  }

  @override
  void destroy() {
    _destroying = true;
    if (io.Platform.isMacOS) {
      unawaited(ServicesBinding.instance.exitApplication(AppExitType.required));
      return;
    }
    _tryNative(() {
      final window = _target;
      if (window == null) return;
      if (Window.isCloseSupported()) {
        _wireNativeEvents();
        window.close();
      }
    });
  }

  @override
  void showSystemMenu(Offset contentPosition) {
    _tryNative(() {
      final window = _target;
      if (window == null || !Window.isSystemMenuSupported()) return;
      window.showSystemMenu(contentPosition.toNative());
    });
  }

  void _wireNativeEvents() {
    if (_nativeListenerId != null) return;
    final window = _target;
    if (window == null || _nativeListenerId != null) return;
    _wasMaximized = window.isMaximized;
    _wasMinimized = window.isMinimized;
    _wasHidden = !window.isVisible;
    _nativeListenerId = _tryNative(() => window.addListener(_onNativeEvent));
  }

  void _unwireNativeEvents() {
    final id = _nativeListenerId;
    if (id == null) return;
    _tryNative(() => _window?.removeListener(id));
    _nativeListenerId = null;
  }

  void _onNativeEvent(WindowEvent event) {
    switch (event) {
      case WindowCloseRequestedEvent(:final request):
        final destroying = _destroying;
        _destroying = false;
        if (destroying) break;
        if (_preventClose) request.cancel();
        _onEvent?.call(DesktopWindowEvent.closeRequested);
      case WindowCreatedEvent():
        // 窗口第一次显示出来。Windows 上这时已经最大化的话，窗口库只记下状态，不发最大化事件；
        // 由第二个实例显示出来的也不经过 [show]。在这里补上，标题栏的按钮才和实际状态一致
        if (_wasHidden && (_window?.isVisible ?? false)) {
          _wasHidden = false;
          _onEvent?.call(DesktopWindowEvent.shown);
        }
        if (!_wasMaximized && isMaximized) {
          _wasMaximized = true;
          _onEvent?.call(DesktopWindowEvent.maximized);
        }
      case WindowFocusedEvent():
        // macOS 从 Dock 点击或外部唤醒隐藏窗口时补发一次 shown 事件，触发推迟的最大化
        if (_wasHidden && (_window?.isVisible ?? false)) {
          _wasHidden = false;
          _onEvent?.call(DesktopWindowEvent.shown);
        }
        _onEvent?.call(DesktopWindowEvent.focused);
      case WindowBlurredEvent():
        _onEvent?.call(DesktopWindowEvent.blurred);
      case WindowMaximizedEvent():
        _wasMinimized = false;
        _wasMaximized = true;
        _onEvent?.call(DesktopWindowEvent.maximized);
      case WindowMinimizedEvent():
        _wasMinimized = true;
      case WindowRestoredEvent():
        final wasMinimized = _wasMinimized;
        final wasMaximized = _wasMaximized;
        _wasMinimized = false;
        _wasMaximized = _tryNative<bool?>(() => _window?.isMaximized) ?? false;
        if (!wasMinimized && wasMaximized && !_wasMaximized) {
          _onEvent?.call(DesktopWindowEvent.unmaximized);
        }
      case WindowEnteredFullScreenEvent() || WindowExitedFullScreenEvent():
        _onEvent?.call(DesktopWindowEvent.fullScreenChanged);
      case WindowMovedEvent():
        _onEvent?.call(DesktopWindowEvent.moved);
      case WindowResizedEvent():
        _onEvent?.call(DesktopWindowEvent.resized);
      default:
        break;
    }
  }
}

/// macOS 隐藏启动（登录项 / `--autostart`）或后台启动时，`WindowManager.getCurrent()`
/// 取不到非 key 窗口；用 `AppDelegate` 在启动期传回的主 `NSWindow*` 地址兜底绑定。
Window? _findHiddenWindowOnMacOS() {
  if (!io.Platform.isMacOS) return null;
  final addr = MacDesktopChannel.instance.mainWindowAddress;
  if (addr == 0) return null;
  return Window.createWithNativeWindow(Pointer<Void>.fromAddress(addr));
}

/// Windows 隐藏启动（`--autostart`）时，`WindowManager.getCurrent()` 基于 `GetActiveWindow()`
/// 取不到隐藏窗口；枚举当前进程唯一承载 `FLUTTERVIEW` 的顶层 `HWND` 作为兜底。
Window? _findHiddenWindowOnWindows() {
  if (!io.Platform.isWindows) return null;
  final hwnd = _findSoleFlutterHostWindow();
  if (hwnd == 0) return null;
  return Window.createWithNativeWindow(Pointer<Void>.fromAddress(hwnd));
}

const int _gwOwner = 4;

typedef _EnumWindowsProcNative = Int32 Function(IntPtr hwnd, IntPtr lParam);

List<int>? _collectedHwnds;

int _collectHwnd(int hwnd, int lParam) {
  _collectedHwnds?.add(hwnd);
  return 1;
}

int _findSoleFlutterHostWindow() {
  final api = _Win32WindowFinder.instance;
  final self = api.getCurrentProcessId();
  return using((arena) {
    final viewClass = 'FLUTTERVIEW'.toNativeUtf16(allocator: arena);
    final processId = arena<Uint32>();
    var found = 0;
    final windows = _collectedHwnds = <int>[];
    try {
      api.enumWindows(Pointer.fromFunction<_EnumWindowsProcNative>(_collectHwnd, 0), 0);
      for (final hwnd in windows) {
        api.getWindowThreadProcessId(hwnd, processId);
        if (processId.value != self) continue;
        if (api.getWindow(hwnd, _gwOwner) != 0) continue;
        if (api.findWindowEx(hwnd, 0, viewClass, nullptr) == 0) continue;
        if (found != 0) return 0;
        found = hwnd;
      }
      return found;
    } finally {
      _collectedHwnds = null;
    }
  });
}

class _Win32WindowFinder {
  _Win32WindowFinder._() {
    final user32 = DynamicLibrary.open('user32.dll');
    final kernel32 = DynamicLibrary.open('kernel32.dll');
    enumWindows = user32.lookupFunction<
      Int32 Function(Pointer<NativeFunction<_EnumWindowsProcNative>>, IntPtr),
      int Function(Pointer<NativeFunction<_EnumWindowsProcNative>>, int)
    >('EnumWindows');
    findWindowEx = user32.lookupFunction<
      IntPtr Function(IntPtr, IntPtr, Pointer<Utf16>, Pointer<Utf16>),
      int Function(int, int, Pointer<Utf16>, Pointer<Utf16>)
    >('FindWindowExW');
    getWindowThreadProcessId = user32.lookupFunction<
      Uint32 Function(IntPtr, Pointer<Uint32>),
      int Function(int, Pointer<Uint32>)
    >('GetWindowThreadProcessId');
    getWindow = user32.lookupFunction<IntPtr Function(IntPtr, Uint32), int Function(int, int)>('GetWindow');
    getCurrentProcessId = kernel32.lookupFunction<Uint32 Function(), int Function()>('GetCurrentProcessId');
  }

  static final _Win32WindowFinder instance = _Win32WindowFinder._();

  late final int Function(Pointer<NativeFunction<_EnumWindowsProcNative>>, int) enumWindows;
  late final int Function(int, int, Pointer<Utf16>, Pointer<Utf16>) findWindowEx;
  late final int Function(int, Pointer<Uint32>) getWindowThreadProcessId;
  late final int Function(int, int) getWindow;
  late final int Function() getCurrentProcessId;
}
