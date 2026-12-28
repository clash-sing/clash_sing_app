import 'package:clash_sing_app/src/ui/widgets/mobile/follow_content_physics.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget page(ScrollController controller, ScrollPhysics physics, ValueNotifier<bool> tall) => MaterialApp(
    home: SingleChildScrollView(
      controller: controller,
      physics: physics,
      child: ValueListenableBuilder<bool>(
        valueListenable: tall,
        builder: (context, isTall, _) =>
            AnimatedContainer(duration: const Duration(milliseconds: 280), height: isTall ? 1200 : 900),
      ),
    ),
  );

  testWidgets('系统默认的滚动：内容变高时页面留在原地（所以要自己跟）', (tester) async {
    final controller = ScrollController();
    final tall = ValueNotifier(false);
    await tester.pumpWidget(page(controller, const ClampingScrollPhysics(), tall));
    tall.value = true;
    await tester.pumpAndSettle();
    expect(controller.position.pixels, 0);
  });

  testWidgets('内容变高的每一帧，页面都在 pixelsFor 给的位置（这里是贴底），同一帧生效', (tester) async {
    final controller = ScrollController();
    final tall = ValueNotifier(false);
    await tester.pumpWidget(page(controller, FollowContentPhysics(pixelsFor: (max) => max), tall));
    // 只在内容高度变化的那一帧生效：开始时页面已经在底
    controller.jumpTo(controller.position.maxScrollExtent);
    tall.value = true;
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(controller.position.pixels, closeTo(controller.position.maxScrollExtent, 0.01));
    }
    await tester.pumpAndSettle();
    expect(controller.position.pixels, closeTo(600, 0.01));
  });

  testWidgets('pixelsFor 返回 null 时不干预；给的位置超出范围时收回范围内', (tester) async {
    final controller = ScrollController();
    final tall = ValueNotifier(false);
    double? Function(double) rule = (_) => null;
    await tester.pumpWidget(page(controller, FollowContentPhysics(pixelsFor: (max) => rule(max)), tall));
    tall.value = true;
    await tester.pumpAndSettle();
    expect(controller.position.pixels, 0);
    rule = (max) => max + 500;
    tall.value = false;
    await tester.pumpAndSettle();
    expect(controller.position.pixels, closeTo(300, 0.01));
  });

  // 到头以后还往下拉：Mac 上内容跟着手指再走一段、松手弹回来；Windows、安卓停在头上
  for (final (platform, bounces) in [
    (TargetPlatform.macOS, true),
    (TargetPlatform.windows, false),
    (TargetPlatform.android, false),
  ]) {
    testWidgets('到头以后接着拉：${bounces ? '拉得动，松手回到头上' : '停在头上'}（${platform.name}）', (tester) async {
      final controller = ScrollController();
      await tester.pumpWidget(page(controller, FollowContentPhysics(pixelsFor: (_) => null), ValueNotifier(true)));
      final hand = await tester.startGesture(const Offset(400, 200), kind: PointerDeviceKind.trackpad);
      await hand.panZoomUpdate(const Offset(400, 200), pan: const Offset(0, 40));
      await tester.pump(const Duration(milliseconds: 16));
      await hand.panZoomUpdate(const Offset(400, 200), pan: const Offset(0, 120));
      await tester.pump(const Duration(milliseconds: 16));
      expect(controller.position.pixels, bounces ? lessThan(-10) : 0);
      await hand.panZoomEnd();
      await tester.pumpAndSettle();
      expect(controller.position.pixels, closeTo(0, 0.01));
    }, variant: TargetPlatformVariant.only(platform));
  }
}
