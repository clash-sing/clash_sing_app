import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上的空状态：一句标题、一句说明、一颗带字的实心按钮，三样居中。
/// 节点页和订阅页用同一个部件，按钮的样子和主页的「添加订阅」一致。
void main() {
  testWidgets('标题、说明、按钮居中排成一列；按钮是实心深色、粗体，点得动', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: Scaffold(
            body: EmptyAction(
              title: '还没有订阅',
              tip: '添加一个订阅以后就能连接。',
              actionKey: const ValueKey('act'),
              actionLabel: '添加订阅',
              onAction: () => taps++,
            ),
          ),
        ),
      );
      final tone = AppTone.of(tester.element(find.byType(EmptyAction)));
      final title = tester.getRect(find.text('还没有订阅'));
      final tip = tester.getRect(find.text('添加一个订阅以后就能连接。'));
      final button = tester.getRect(find.byKey(const ValueKey('act')));
      expect(title.center.dx, closeTo(400, 1));
      expect(tip.center.dx, closeTo(400, 1));
      expect(button.center.dx, closeTo(400, 1));
      expect(title.bottom, lessThanOrEqualTo(tip.top));
      expect(tip.bottom, lessThan(button.top));
      // 和主页那颗「添加订阅」同一颗按钮
      expect(find.byKey(const ValueKey('act')), findsOneWidget);
      expect(tester.widget(find.byKey(const ValueKey('act'))), isA<IdleActionButton>());
      final fill = tester.widget<Material>(
        find.descendant(of: find.byKey(const ValueKey('act')), matching: find.byType(Material)).first,
      );
      expect(fill.color, tone.sel);
      final label = tester.widget<Text>(find.text('添加订阅')).style!;
      expect(label.fontWeight, FontWeight.w700);
      expect(label.color, tone.onSel);
      await tester.tap(find.byKey(const ValueKey('act')));
      expect(taps, 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('窗口很矮、字号很大：放不下时自己滚动，不溢出，按钮够得着', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(480, 260);
      addTearDown(tester.view.reset);
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: MediaQuery.withClampedTextScaling(
            minScaleFactor: 2,
            maxScaleFactor: 2,
            child: Scaffold(
              body: EmptyAction(
                title: '还没有订阅',
                tip: '添加一个订阅以后就能连接。',
                actionKey: const ValueKey('act'),
                actionLabel: '添加订阅',
                onAction: () => taps++,
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('act')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('act')));
      expect(taps, 1);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('标题上面是一只睡着的猫（和没连接的主页同一个标志），读屏不读它', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          home: Scaffold(
            body: EmptyAction(
              title: '还没有订阅',
              actionKey: const ValueKey('act'),
              actionLabel: '添加订阅',
              onAction: () {},
            ),
          ),
        ),
      );
      final mark = find.byType(AsleepLogo);
      expect(mark, findsOneWidget);
      expect(tester.getRect(mark).bottom, lessThan(tester.getRect(find.text('还没有订阅')).top));
      expect(tester.getRect(mark).center.dx, closeTo(400, 1));
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
