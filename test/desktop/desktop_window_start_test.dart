import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/storage/settings_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// 桌面的窗口在界面画出来以后才显示：先设好尺寸和位置，不显示一个空的窗口。
void main() {
  setUp(SettingsStorage.mockInit);

  List<String> mockWindow(WidgetTester tester) {
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    const window = MethodChannel('window_manager');
    const screen = MethodChannel('dev.leanflutter.plugins/screen_retriever');
    messenger.setMockMethodCallHandler(window, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        'isFullScreen' || 'isMaximized' || 'isMinimized' || 'isVisible' => false,
        'getBounds' => {'x': 0.0, 'y': 0.0, 'width': 800.0, 'height': 600.0},
        _ => true,
      };
    });
    messenger.setMockMethodCallHandler(screen, (call) async => null);
    addTearDown(() {
      messenger.setMockMethodCallHandler(window, null);
      messenger.setMockMethodCallHandler(screen, null);
    });
    return calls;
  }

  testWidgets('准备窗口时只设尺寸和位置；显示放到另一步', (tester) async {
    final calls = mockWindow(tester);

    await prepareDesktopWindow();
    expect(calls, contains('setBounds'));
    expect(calls, isNot(contains('show')));

    await showDesktopWindow();
    expect(calls, containsAllInOrder(['setBounds', 'show', 'focus']));
  });

  testWidgets('上次退出时最大化：准备时不最大化，显示那一步才最大化', (tester) async {
    final calls = mockWindow(tester);
    SettingsStorage().windowMaximized = true;

    await prepareDesktopWindow();
    expect(calls, isNot(contains('maximize')));
    expect(calls, isNot(contains('show')));

    await showDesktopWindow();
    expect(calls, containsAllInOrder(['maximize', 'show', 'focus']));
  });
}
