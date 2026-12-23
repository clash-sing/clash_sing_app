import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:window_manager/window_manager.dart';

class _FakeDesktopWindowAdapter implements DesktopWindowAdapter {
  final List<String> calls = [];
  bool maximized = false;
  bool minimized = false;
  bool fullScreen = false;
  bool visible = false;
  bool focused = true;
  bool preventClose = false;
  Rect currentBounds = const Rect.fromLTWH(0, 0, 800, 600);
  double pixelRatio = 1.0;
  DesktopWindowEventCallback? _onEvent;

  @override
  bool get isMaximized => maximized;

  @override
  bool get isMinimized => minimized;

  @override
  bool get isFullScreen => fullScreen;

  @override
  bool get isVisible => visible;

  @override
  bool get isFocused => focused;

  @override
  Rect get bounds => currentBounds;

  @override
  double get devicePixelRatio => pixelRatio;

  @override
  void attach(DesktopWindowEventCallback onEvent) {
    _onEvent = onEvent;
  }

  @override
  void detach() {
    _onEvent = null;
  }

  @override
  void configure({
    required Size size,
    required Size minimumSize,
    required String title,
    required TitleBarStyle titleBarStyle,
    Offset? position,
  }) {
    calls.add('configure');
    currentBounds = (position ?? currentBounds.topLeft) & size;
  }

  @override
  void setPreventClose(bool prevent) {
    calls.add('setPreventClose:$prevent');
    preventClose = prevent;
  }

  @override
  void show() {
    calls.add('show');
    final wasVisible = visible;
    visible = true;
    if (!wasVisible) _onEvent?.call(DesktopWindowEvent.shown);
  }

  @override
  void focus() {
    calls.add('focus');
    focused = true;
  }

  @override
  void hide() {
    calls.add('hide');
    visible = false;
  }

  @override
  void minimize() {
    calls.add('minimize');
    minimized = true;
  }

  @override
  void maximize() {
    calls.add('maximize');
    maximized = true;
  }

  @override
  void unmaximize() {
    calls.add('unmaximize');
    maximized = false;
  }

  @override
  void requestClose() {
    calls.add('requestClose');
    _onEvent?.call(DesktopWindowEvent.closeRequested);
  }

  @override
  void destroy() {
    calls.add('destroy');
    visible = false;
  }

  @override
  void showSystemMenu(Offset contentPosition) {
    calls.add('showSystemMenu');
  }
}

/// 桌面的窗口在界面画出来以后才显示：先设好尺寸和位置，不显示一个空的窗口。
void main() {
  setUp(SettingsStorage.mockInit);

  _FakeDesktopWindowAdapter mockWindow(WidgetTester tester) {
    final adapter = _FakeDesktopWindowAdapter();
    DesktopWindow.instance.debugAdapter = adapter;
    final messenger = tester.binding.defaultBinaryMessenger;
    const screen = MethodChannel('dev.leanflutter.plugins/screen_retriever');
    messenger.setMockMethodCallHandler(screen, (call) async => null);
    addTearDown(() {
      DesktopWindow.instance.debugAdapter = null;
      messenger.setMockMethodCallHandler(screen, null);
    });
    return adapter;
  }

  testWidgets('准备窗口时只设尺寸和位置；显示放到另一步', (tester) async {
    final adapter = mockWindow(tester);

    await prepareDesktopWindow();
    expect(adapter.calls, contains('configure'));
    expect(adapter.calls, isNot(contains('show')));

    await showDesktopWindow();
    expect(adapter.calls, containsAllInOrder(['configure', 'show', 'focus']));
  });

  testWidgets('上次退出时最大化：准备时不最大化，显示那一步才最大化', (tester) async {
    final adapter = mockWindow(tester);
    SettingsStorage().windowMaximized = true;

    await prepareDesktopWindow();
    expect(adapter.calls, isNot(contains('maximize')));
    expect(adapter.calls, isNot(contains('show')));

    await showDesktopWindow();
    expect(adapter.calls, containsAllInOrder(['maximize', 'show', 'focus']));
  });

  testWidgets('窗口监听可触发关闭与显示回调，销毁时走 destroy', (tester) async {
    final adapter = mockWindow(tester);
    var closed = 0;
    var shown = 0;
    final listener = _TestListener(
      onClose: () => closed++,
      onShown: () => shown++,
    );
    DesktopWindow.instance.addListener(listener);
    addTearDown(() => DesktopWindow.instance.removeListener(listener));

    DesktopWindow.instance.requestClose();
    expect(closed, 1);

    DesktopWindow.instance.show();
    expect(shown, 1);

    DesktopWindow.instance.hide();
    expect(adapter.visible, isFalse);

    DesktopWindow.instance.destroy();
    expect(adapter.calls, contains('destroy'));
  });
}

class _TestListener with DesktopWindowListener {
  _TestListener({this.onClose, this.onShown});
  final VoidCallback? onClose;
  final VoidCallback? onShown;

  @override
  void onWindowClose() => onClose?.call();

  @override
  void onWindowShown() => onShown?.call();
}
