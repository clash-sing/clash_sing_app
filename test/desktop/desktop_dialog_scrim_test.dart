import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上对话框背后压暗的那一层：按当前主题取遮罩色。深色下用浅色那一层几乎看不出。
void main() {
  Color barrierColor(WidgetTester tester) =>
      tester.widgetList<ModalBarrier>(find.byType(ModalBarrier)).map((b) => b.color).nonNulls.last;

  for (final (name, theme, brightness) in [('浅色', lightTheme, Brightness.light), ('深色', darkTheme, Brightness.dark)]) {
    final scrim = AppTone.resolve(brightness, connected: false).scrim;

    testWidgets('$name：小对话框背后是这个主题的遮罩色', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDesktopDialog<void>(context, builder: (_) => const Text('panel')),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(barrierColor(tester), scrim);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('$name：表单对话框背后是这个主题的遮罩色', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    Navigator.of(context).push(const DesktopDialogPage<void>(child: Text('form')).createRoute(context)),
                child: const Text('open'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(barrierColor(tester), scrim);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('$name：对话框开着时窗口顶条压暗用同一个颜色', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      DesktopDialogRoute.open.value = 1;
      try {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: const Scaffold(body: WindowCaptionBar(child: Text('内容'))),
          ),
        );
        await tester.pumpAndSettle();
        final box = tester.widget<AnimatedContainer>(
          find.ancestor(of: find.byKey(const ValueKey('window-caption')), matching: find.byType(AnimatedContainer)),
        );
        // 叠层的算法有浮点误差：按 8 位的颜色比
        expect((box.foregroundDecoration! as BoxDecoration).color!.toARGB32(), scrim.toARGB32());
      } finally {
        DesktopDialogRoute.open.value = 0;
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('打开和关上对话框的途中：窗口顶条和后面的界面压暗得一样深', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          builder: (context, child) => WindowCaptionBar(child: child!),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.of(
                  context,
                ).push(const DesktopDialogPage<void>(child: Text('form')).createRoute(context)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      double caption() {
        final container = find.ancestor(
          of: find.byKey(const ValueKey('window-caption')),
          matching: find.byType(AnimatedContainer),
        );
        final box = tester.widgetList<DecoratedBox>(
          find.descendant(of: container, matching: find.byType(DecoratedBox)),
        ).firstWhere((b) => b.position == DecorationPosition.foreground);
        return (box.decoration as BoxDecoration).color!.a;
      }

      Future<void> same(String when) async {
        for (var t = 0; t < 100; t += 20) {
          await tester.pump(const Duration(milliseconds: 20));
          expect(caption(), closeTo(barrierColor(tester).a, 0.02), reason: '$when $t 毫秒');
        }
      }

      await tester.tap(find.text('open'));
      await tester.pump();
      await same('打开');
      await tester.pumpAndSettle();
      Navigator.of(tester.element(find.text('form'))).pop();
      await tester.pump();
      await same('关上');
      await tester.pumpAndSettle();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
