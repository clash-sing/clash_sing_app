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
    await tester.pump();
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

  testWidgets('macOS：窗口一变成整屏的大小就收起，不等系统的全屏动画放完', (tester) async {
    await tester.pumpWidget(app);
    await to(tester, true, DesktopWindowEvent.resized);
    expect(top(tester), 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('macOS：打开时已经是全屏，一开始就不留那一条', (tester) async {
    window.fullScreen = true;
    await tester.pumpWidget(app);
    expect(top(tester), 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('Windows：三个按钮画在这一条里，一直留着', (tester) async {
    await tester.pumpWidget(app);
    await to(tester, true, DesktopWindowEvent.fullScreenChanged);
    expect(find.byKey(strip), findsOneWidget);
    expect(top(tester), WindowCaptionBar.height);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
}
