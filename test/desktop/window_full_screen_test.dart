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

  testWidgets('macOS：窗口一变成整屏的大小就收起，不等系统的全屏动画放完', (tester) async {
    await tester.pumpWidget(app);
    await to(tester, true, DesktopWindowEvent.resized);
    expect(top(tester), 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  for (final fullScreen in [true, false]) {
    testWidgets('macOS：${fullScreen ? '进' : '退'}全屏时那一条平滑地${fullScreen ? '收起' : '展开'}，不跳', (tester) async {
      // 走一遍，记下每一帧的位置；[repeats]：走到第几帧时又来一次什么事件
      Future<List<double>> run([Map<int, DesktopWindowEvent> repeats = const {}]) async {
        await tester.pumpWidget(const SizedBox());
        window.fullScreen = !fullScreen;
        await tester.pumpWidget(app);
        final from = top(tester);
        window.fullScreen = fullScreen;
        window.send(DesktopWindowEvent.resized);
        await tester.pump();
        expect(top(tester), from, reason: '第一帧还在原来的位置');
        final tops = [from];
        while (tester.binding.hasScheduledFrame) {
          await tester.pump(const Duration(milliseconds: 16));
          tops.add(top(tester));
          if (repeats[tops.length] case final event?) window.send(event);
        }
        return tops;
      }

      final plain = await run();
      // 系统的动画里窗口大小又变了一次，放完时又来一次：接着走，不重新起步
      final tops = await run({6: DesktopWindowEvent.fullScreenChanged, 12: DesktopWindowEvent.resized});
      expect(tops, plain, reason: '重复的事件不改变任何一帧的位置');
      expect(tops.last, fullScreen ? 0 : WindowCaptionBar.height);
      final steps = [for (var i = 1; i < tops.length; i++) fullScreen ? tops[i - 1] - tops[i] : tops[i] - tops[i - 1]];
      expect(steps.every((d) => d >= 0 && d < 6), isTrue, reason: '一直朝一个方向走，没有一步跨很远：$steps');
      expect(tops.length, inInclusiveRange(15, 32));
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }

  testWidgets('macOS：系统关了动画，直接收起', (tester) async {
    await tester.pumpWidget(const MediaQuery(data: MediaQueryData(disableAnimations: true), child: app));
    window.fullScreen = true;
    window.send(DesktopWindowEvent.resized);
    await tester.pump();
    expect(top(tester), 0);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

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
