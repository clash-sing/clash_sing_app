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

  testWidgets('macOS 最大化是一段动画：中途的尺寸不记，还原以后还是最大化之前的那个', (tester) async {
    final adapter = mockWindow(tester);
    const normal = Rect.fromLTWH(292, 77, 856, 700);
    adapter.currentBounds = normal;
    saveWindowBoundsSoon();
    await tester.pump(const Duration(seconds: 1));
    expect(SettingsStorage().windowBounds?.bounds, normal);

    for (final width in [1000.0, 1200.0, 1424.0]) {
      adapter.currentBounds = Rect.fromLTWH(8, 31, width, 793);
      saveWindowBoundsSoon();
      await tester.pump(const Duration(milliseconds: 16));
    }
    adapter.currentBounds = const Rect.fromLTWH(0, 30, 1440, 795);
    adapter.maximized = true;
    saveWindowBoundsSoon();
    await tester.pump(const Duration(seconds: 1));

    expect(SettingsStorage().windowMaximized, isTrue);
    expect(SettingsStorage().windowBounds?.bounds, normal);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('改完大小马上关窗口：关的时候记下，不用等', (tester) async {
    final adapter = mockWindow(tester);
    adapter.currentBounds = const Rect.fromLTWH(10, 20, 900, 700);
    saveWindowBoundsSoon();
    saveWindowBounds();
    expect(SettingsStorage().windowBounds?.bounds, const Rect.fromLTWH(10, 20, 900, 700));
    await tester.pump(const Duration(seconds: 1));
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Windows 没有最大化动画，马上记：改完大小马上最大化，普通尺寸不丢', (tester) async {
    final adapter = mockWindow(tester);
    const resized = Rect.fromLTWH(10, 20, 900, 700);
    adapter.currentBounds = resized;
    saveWindowBoundsSoon();
    await tester.pump(const Duration(milliseconds: 100));

    adapter.currentBounds = const Rect.fromLTWH(0, 0, 1920, 1040);
    adapter.maximized = true;
    saveWindowBoundsSoon();
    await tester.pump(const Duration(seconds: 1));

    expect(SettingsStorage().windowBounds?.bounds, resized, reason: '最大化之前改过的尺寸没有记下');
    expect(SettingsStorage().windowMaximized, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  testWidgets('Windows 没有最大化动画，马上记：最大化后马上最小化，最大化不丢', (tester) async {
    final adapter = mockWindow(tester);
    adapter.maximized = true;
    saveWindowBoundsSoon();
    await tester.pump(const Duration(milliseconds: 100));

    adapter.minimized = true;
    await tester.pump(const Duration(seconds: 1));

    expect(SettingsStorage().windowMaximized, isTrue, reason: '最小化之前的最大化没有记下');
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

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
