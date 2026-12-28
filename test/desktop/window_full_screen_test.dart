import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Window extends Fake implements DesktopWindowAdapter {
  bool fullScreen = false;
  late DesktopWindowEventCallback send;

  @override
  bool get isFullScreen => fullScreen;

  @override
  bool get isMaximized => false;

  @override
  void attach(DesktopWindowEventCallback onEvent) => send = onEvent;

  @override
  void detach() {}

  @override
  void setPreventClose(bool prevent) {}
}

/// macOS 全屏时系统的红黄绿三个按钮收起来了，窗口顶上给它们留的那一条也收起，内容铺到屏幕最上面。
void main() {
  late _Window window;
  setUp(() => DesktopWindow.instance.debugAdapter = window = _Window());
  tearDown(() => DesktopWindow.instance.debugAdapter = null);

  const strip = ValueKey('window-caption');
  const app = MaterialApp(
    home: Scaffold(
      body: WindowCaptionBar(child: SizedBox.expand(key: ValueKey('content'), child: TextField())),
    ),
  );
  double top(WidgetTester tester) => tester.getRect(find.byKey(const ValueKey('content'))).top;

  Future<void> to(WidgetTester tester, bool fullScreen, DesktopWindowEvent event) async {
    window.fullScreen = fullScreen;
    window.send(event);
    await tester.pumpAndSettle();
  }

  testWidgets('macOS：进全屏时顶上那一条收起，内容铺到最上面；退出时回来，正在填的内容不丢', (tester) async {
    await tester.pumpWidget(app);
    expect(top(tester), WindowCaptionBar.height);
    await tester.enterText(find.byType(TextField), '填到一半');

    await to(tester, true, DesktopWindowEvent.fullScreenChanged);
    expect(find.byKey(strip), findsNothing);
    expect(top(tester), 0);
    expect(find.text('填到一半'), findsOneWidget);

    await to(tester, false, DesktopWindowEvent.fullScreenChanged);
    expect(tester.getRect(find.byKey(strip)).height, WindowCaptionBar.height);
    expect(top(tester), WindowCaptionBar.height);
    expect(find.text('填到一半'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  // 系统的全屏动画放的是它先拍下的窗口画面：App 在动画里再动，看到的是动画放完时跳一下。
  // 所以窗口换成新大小后画的第一帧就要是最后的样子，这时还没有任何窗口事件
  for (final fullScreen in [true, false]) {
    testWidgets('macOS：${fullScreen ? '进' : '退'}全屏时，窗口换了大小的第一帧就是最后的样子', (tester) async {
      addTearDown(tester.view.reset);
      const screen = Size(1728, 1084), normal = Size(856, 700);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = fullScreen ? normal : screen;
      window.fullScreen = !fullScreen;
      await tester.pumpWidget(app);
      expect(top(tester), fullScreen ? WindowCaptionBar.height : 0);

      window.fullScreen = fullScreen;
      tester.view.physicalSize = fullScreen ? screen : normal;
      await tester.pump();
      expect(tester.getRect(find.byKey(const ValueKey('content'))).bottom, tester.view.physicalSize.height);
      expect(top(tester), fullScreen ? 0 : WindowCaptionBar.height);
      expect(tester.binding.hasScheduledFrame, isFalse, reason: '后面没有动画');
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }

  testWidgets('macOS：打开时已经是全屏，一开始就不留那一条', (tester) async {
    window.fullScreen = true;
    await tester.pumpWidget(app);
    expect(top(tester), 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('没有这一条的平台：打开再关掉窗口不出错', (tester) async {
    await tester.pumpWidget(app);
    expect(top(tester), 0);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  }, variant: const TargetPlatformVariant({TargetPlatform.linux, TargetPlatform.android}));

  testWidgets('Windows：三个按钮画在这一条里，一直留着', (tester) async {
    await tester.pumpWidget(app);
    await to(tester, true, DesktopWindowEvent.fullScreenChanged);
    expect(find.byKey(strip), findsOneWidget);
    expect(top(tester), WindowCaptionBar.height);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
