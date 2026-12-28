import 'package:clash_sing_app/src/ui/widgets/mobile/follow_content_physics.dart';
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
}
