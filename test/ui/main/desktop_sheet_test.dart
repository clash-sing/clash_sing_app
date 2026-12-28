import 'dart:ui' as ui;

import 'package:clash_sing_app/src/desktop/desktop_window.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_sidebar.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shell_rig.dart';

class _FullScreenWindow extends Fake implements DesktopWindowAdapter {
  bool fullScreen = true;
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

void main() {
  late ShellRig rig;
  setUp(() => rig = ShellRig());
  tearDown(() => rig.dispose());

  final page = find.byKey(pageBodyKey);
  ClipRRect sheetOf(WidgetTester tester) =>
      tester.widget<ClipRRect>(find.ancestor(of: page, matching: find.byType(ClipRRect)).last);

  testWidgets('内容面贴住窗口的右边和下边，只有靠侧栏的上角是圆的', (tester) async {
    await rig.pump(tester, width: 1000);
    final sheet = tester.getRect(find.byWidget(sheetOf(tester)));
    expect(sheet.right, 1000);
    expect(sheet.bottom, 700);
    expect(sheet.top, 0, reason: '上面是窗口的顶条，已经隔开了');
    expect(sheet.left, DesktopSidebar.width);

    final radius = sheetOf(tester).borderRadius.resolve(TextDirection.ltr);
    expect(radius.topLeft.x, greaterThan(0));
    expect([radius.topRight, radius.bottomLeft, radius.bottomRight], everyElement(Radius.zero));
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('内容面靠侧栏的一边和上边有一条细线；贴着窗口的右边和下边没有', (tester) async {
    const key = ValueKey('window');
    await rig.pump(tester, width: 1000, builder: (_, child) => RepaintBoundary(key: key, child: child));
    final sheet = tester.getRect(find.byWidget(sheetOf(tester)));
    final data = await tester.runAsync(() async {
      final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(key)).toImage();
      return image.toByteData(format: ui.ImageByteFormat.rawRgba);
    });
    int at(double x, double y) => data!.getUint32((y.toInt() * 1000 + x.toInt()) * 4);
    final plain = at(sheet.center.dx, sheet.center.dy);
    expect(at(sheet.left, sheet.center.dy), isNot(plain));
    expect(at(sheet.center.dx, sheet.top), isNot(plain));
    expect(at(sheet.left + 1, sheet.center.dy), plain, reason: '只有一个像素宽');
    expect([at(999, sheet.center.dy), at(sheet.center.dx, 699)], everyElement(plain));
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('macOS 全屏：内容面的上边贴住屏幕，没有圆角和上边的细线；靠侧栏的细线照旧', (tester) async {
    DesktopWindow.instance.debugAdapter = _FullScreenWindow();
    addTearDown(() => DesktopWindow.instance.debugAdapter = null);
    const key = ValueKey('window');
    await rig.pump(
      tester,
      width: 1000,
      builder: (_, child) => RepaintBoundary(key: key, child: WindowCaptionBar(child: child!)),
    );
    final sheet = tester.getRect(find.byWidget(sheetOf(tester)));
    expect(sheet.top, 0);
    final data = await tester.runAsync(() async {
      final image = await tester.renderObject<RenderRepaintBoundary>(find.byKey(key)).toImage();
      return image.toByteData(format: ui.ImageByteFormat.rawRgba);
    });
    int at(double x, double y) => data!.getUint32((y.toInt() * 1000 + x.toInt()) * 4);
    final plain = at(sheet.center.dx, sheet.center.dy);
    expect(at(sheet.center.dx, 0), plain, reason: '上边没有细线');
    expect(at(sheet.left + 1, 0), plain, reason: '左上角是直的');
    expect(at(sheet.left, sheet.center.dy), isNot(plain), reason: '靠侧栏的细线');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('macOS 进全屏的过程里，内容面的圆角和上边的细线跟着顶条一起变小、变细，不是一下子消失', (tester) async {
    final window = _FullScreenWindow()..fullScreen = false;
    DesktopWindow.instance.debugAdapter = window;
    addTearDown(() => DesktopWindow.instance.debugAdapter = null);
    await rig.pump(tester, width: 1000, builder: (_, child) => WindowCaptionBar(child: child!));
    double radius() => (sheetOf(tester).borderRadius.resolve(TextDirection.ltr)).topLeft.x;
    double top() => tester.getRect(find.byWidget(sheetOf(tester))).top;
    BorderDirectional border() {
      final box = find.descendant(of: find.byWidget(sheetOf(tester)), matching: find.byType(DecoratedBox)).first;
      return (tester.widget<DecoratedBox>(box).decoration as BoxDecoration).border! as BorderDirectional;
    }

    expect(radius(), 14);
    expect(border().top.width, 1);

    window.fullScreen = true;
    window.send(DesktopWindowEvent.resized);
    await tester.pump();
    var between = 0;
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(radius() / 14, closeTo(top() / WindowCaptionBar.height, 0.02));
      expect(border().top.width, closeTo(top() / WindowCaptionBar.height, 0.02), reason: '上边的细线跟着变细');
      expect([border().start.style, border().start.width], [BorderStyle.solid, 1], reason: '靠侧栏的细线一直在');
      if (radius() > 0 && radius() < 14) between++;
    }
    expect(between, greaterThan(8));
    expect(radius(), 0);
    expect(border().top, BorderSide.none, reason: '收完之后上边没有细线');
    expect(tester.takeException(), isNull);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('鼠标操作的平台：每一页都拿到整个页面区，多宽由页面自己限', (tester) async {
    final rig = ShellRig();
    addTearDown(rig.dispose);
    await rig.pump(tester, width: 1536);
    for (final label in ['主页', '节点', '订阅', '规则', '设置']) {
      await tester.tap(find.text(label).first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getSize(find.byType(Scaffold).last).width, 1536 - DesktopSidebar.width, reason: label);
    }
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));
}
