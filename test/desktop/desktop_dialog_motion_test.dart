import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/desktop/window_caption_bar.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 对话框打开、收起的过程：面先慢后快地淡出，窗口顶条和后面的界面同步变暗、变亮。
void main() {
  final navigator = GlobalKey<NavigatorState>();

  /// 和正式界面一样：顶条在导航器外面。
  Future<void> pump(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(Brightness.light, connected: false).copyWith(platform: defaultTargetPlatform),
      builder: (_, child) => WindowCaptionBar(child: child!),
      navigatorKey: navigator,
      home: const Scaffold(body: Text('page')),
    ),
  );

  double barrier(WidgetTester tester) {
    final barriers = tester.widgetList<AnimatedModalBarrier>(find.byType(AnimatedModalBarrier));
    return barriers.isEmpty ? 0 : (barriers.last.color.value?.a ?? 0);
  }

  double strip(WidgetTester tester) {
    final box = tester.widgetList<DecoratedBox>(
      find.ancestor(of: find.byKey(const ValueKey('window-caption')), matching: find.byType(DecoratedBox)),
    );
    return box
        .firstWhere((b) => b.position == DecorationPosition.foreground)
        .decoration
        .let((d) => (d as BoxDecoration).color!.a);
  }

  void open(bool form) => form
      ? navigator.currentState!.push(
          const DesktopDialogPage<void>(child: Text('panel')).createRoute(navigator.currentContext!),
        )
      : showDesktopDialog<void>(navigator.currentContext!, builder: (_) => const Text('panel'));

  for (final form in [true, false]) {
    testWidgets('${form ? '表单' : '小'}对话框：打开、收起时顶条和后面的界面一样暗', (tester) async {
      await pump(tester);
      final full = AppTone.resolve(Brightness.light, connected: false).scrim.a;
      Future<void> follow(String what) async {
        var between = 0;
        for (var i = 0; i < 20; i++) {
          final (a, b) = (strip(tester), barrier(tester));
          expect(a, closeTo(b, 0.02), reason: '$what 第 $i 帧');
          if (b > full * 0.2 && b < full * 0.8) between++;
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(between, greaterThan(1), reason: '$what：量到了过渡中间');
      }

      open(form);
      await tester.pump();
      await follow('打开');
      expect(strip(tester), closeTo(full, 0.01));
      navigator.currentState!.pop();
      await tester.pump();
      await follow('收起');
      expect(strip(tester), 0);
      await tester.pumpAndSettle();
    }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));
  }

  testWidgets('表单对话框收起：先慢后快，不是一上来就掉得很急', (tester) async {
    await pump(tester);
    open(true);
    await tester.pumpAndSettle();
    double opacity() => tester
        .widgetList<FadeTransition>(find.ancestor(of: find.text('panel'), matching: find.byType(FadeTransition)))
        .map((f) => f.opacity.value)
        .reduce((a, b) => a * b);
    expect(opacity(), 1);
    navigator.currentState!.pop();
    await tester.pump();
    await tester.pump(Motion.fade ~/ 4);
    expect(opacity(), greaterThan(0.75), reason: '走了四分之一');
    await tester.pump(Motion.fade ~/ 4);
    expect(opacity(), greaterThan(0.5), reason: '走了一半');
    await tester.pumpAndSettle();
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
