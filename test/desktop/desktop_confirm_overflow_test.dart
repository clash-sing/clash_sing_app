import 'package:clash_sing_app/src/desktop/initial_window.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上的确认框：说明很长、系统文字放大、按钮上的词很长时，两颗键都还在窗口里，
/// 不溢出；内容不长时和原来一样。
void main() {
  const ok = ValueKey('confirm-ok');
  const cancel = ValueKey('confirm-cancel');
  const panel = ValueKey('confirm-panel');

  Future<void> open(
    WidgetTester tester, {
    required Size window,
    String? message,
    String confirmLabel = '删除',
    String? cancelLabel,
    double textScale = 1,
    bool destructive = true,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = window;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showConfirmSheet(
                context,
                title: '删除订阅？',
                message: message,
                confirmLabel: confirmLabel,
                cancelLabel: cancelLabel,
                destructive: destructive,
              ),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
  }

  Future<void> close(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  }

  /// 两颗键整个在窗口里，也在对话框那块面里。
  void expectKeysInside(WidgetTester tester, Size window, String what) {
    final screen = Offset.zero & window;
    final sheet = tester.getRect(find.byKey(panel));
    for (final key in [ok, cancel]) {
      final rect = tester.getRect(find.byKey(key));
      expect(screen.contains(rect.topLeft) && screen.contains(rect.bottomRight - const Offset(0.01, 0.01)), isTrue,
          reason: '$what：$key 应整个在窗口里（$rect）');
      expect(rect.left >= sheet.left && rect.right <= sheet.right && rect.bottom <= sheet.bottom, isTrue,
          reason: '$what：$key 应在对话框里（$rect / $sheet）');
    }
    expect(screen.contains(sheet.topLeft) && sheet.bottom <= window.height, isTrue, reason: '$what：对话框应在窗口里');
  }

  final longMessage = '示例订阅 example.com ' * 100;

  for (final window in const [Size(856, 700), minimumWindowSize]) {
    testWidgets('说明很长（${longMessage.length} 个字符）、窗口 ${window.width.toInt()}×${window.height.toInt()}：不溢出，两颗键在窗口里，点得到', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        expect(longMessage.length, greaterThanOrEqualTo(1500));
        await open(tester, window: window, message: longMessage);
        expect(tester.takeException(), isNull, reason: '说明很长时确认框不应溢出');
        expectKeysInside(tester, window, '说明很长');
        await tester.tap(find.byKey(cancel));
        await tester.pumpAndSettle();
        expect(find.byKey(panel), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('英文的长按钮、文字放大 2 倍、窗口 ${window.width.toInt()}×${window.height.toInt()}：不溢出，两颗键在窗口里', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        await open(
          tester,
          window: window,
          message: 'This cannot be undone.',
          confirmLabel: 'Delete subscription',
          cancelLabel: 'Keep subscription',
          textScale: 2,
        );
        expect(tester.takeException(), isNull, reason: '按钮很长、文字放大时确认框不应溢出');
        expectKeysInside(tester, window, '文字放大 2 倍');
        await close(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('说明很长又文字放大 2 倍、窗口 ${window.width.toInt()}×${window.height.toInt()}：不溢出，两颗键在窗口里', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        await open(
          tester,
          window: window,
          message: longMessage,
          confirmLabel: 'Delete subscription',
          cancelLabel: 'Keep subscription',
          textScale: 2,
        );
        expect(tester.takeException(), isNull);
        expectKeysInside(tester, window, '说明很长、文字放大 2 倍');
        await close(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  for (final (platform, primaryFirst) in const [(TargetPlatform.windows, true), (TargetPlatform.macOS, false)]) {
    testWidgets('内容不长、字号默认（$platform）：两颗键并排在右下角，先后按平台的习惯', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      try {
        await open(tester, window: const Size(856, 700), message: '这个操作不能撤销。');
        final sheet = tester.getRect(find.byKey(panel));
        final okRect = tester.getRect(find.byKey(ok));
        final cancelRect = tester.getRect(find.byKey(cancel));
        expect(sheet.width, 360);
        // 同一行
        expect(okRect.center.dy, closeTo(cancelRect.center.dy, 0.01));
        final (first, last) = primaryFirst ? (okRect, cancelRect) : (cancelRect, okRect);
        // 两颗键隔 8，后一颗贴着内边距（24）的右边，下面也留 24
        expect(last.left - first.right, closeTo(8, 0.01));
        expect(sheet.right - last.right, closeTo(24, 0.01));
        expect(sheet.bottom - last.bottom, closeTo(24, 0.01));
        await close(tester);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  }

  testWidgets('英文的长按钮、文字放大 2 倍，放不下一行：换行以后先后还是按平台的习惯（Windows 主动作在前）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(
        tester,
        window: minimumWindowSize,
        confirmLabel: 'Delete subscription',
        cancelLabel: 'Keep subscription',
        textScale: 2,
      );
      final okRect = tester.getRect(find.byKey(ok));
      final cancelRect = tester.getRect(find.byKey(cancel));
      expect(okRect.bottom, lessThanOrEqualTo(cancelRect.top));
      await close(tester);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
