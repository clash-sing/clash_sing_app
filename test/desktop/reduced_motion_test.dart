import 'package:clash_sing_app/src/desktop/reduced_motion.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Windows、macOS 的引擎不告诉 App 系统关没关动画：自己读，放进 MediaQuery，界面照着直接换。
void main() {
  Widget app(ReducedMotion motion, void Function(bool still) seen) => ReducedMotionScope(
    motion: motion,
    child: MaterialApp(
      home: Builder(
        builder: (context) {
          seen(MediaQuery.disableAnimationsOf(context));
          return const SizedBox();
        },
      ),
    ),
  );

  testWidgets('系统关了动画：页面里读到的是关了；用户改了设置回到窗口，再读一次就跟着变', (tester) async {
    var system = true;
    final motion = ReducedMotion(read: () async => system);
    bool? still;
    await motion.refresh();
    await tester.pumpWidget(app(motion, (v) => still = v));
    expect(still, isTrue);
    system = false;
    await motion.refresh();
    await tester.pump();
    expect(still, isFalse);
  });

  testWidgets('读不到时当作没关', (tester) async {
    final motion = ReducedMotion(read: () async => throw StateError('没有这个接口'));
    bool? still;
    await motion.refresh();
    await tester.pumpWidget(app(motion, (v) => still = v));
    expect(still, isFalse);
  });

  testWidgets('引擎自己报了关动画（手机上）：不改它', (tester) async {
    bool? still;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: app(ReducedMotion(read: () async => false), (v) => still = v),
      ),
    );
    expect(still, isTrue);
  });
}
