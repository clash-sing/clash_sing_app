import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<bool?> open(WidgetTester tester, {required bool destructive}) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showConfirmSheet(
                  context,
                  title: '删除订阅？',
                  message: '这个操作不能撤销。',
                  confirmLabel: '删除',
                  destructive: destructive,
                );
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('鼠标操作的平台：确认是屏幕中间的一块小对话框，两颗按钮在右下角，不是从底部升起的面板', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await open(tester, destructive: true);
      expect(find.byType(BottomSheet), findsNothing);
      final panel = tester.getRect(find.byKey(const ValueKey('confirm-panel')));
      expect(panel.width, lessThanOrEqualTo(380));
      expect(panel.center.dx, closeTo(500, 1));
      expect(panel.center.dy, closeTo(400, 40));
      final ok = tester.getRect(find.byKey(const ValueKey('confirm-ok')));
      final cancel = tester.getRect(find.byKey(const ValueKey('confirm-cancel')));
      expect(ok.width, lessThan(160));
      expect(cancel.right, lessThanOrEqualTo(ok.left));
      expect(ok.right, greaterThan(panel.right - 40));
      await tester.tap(find.byKey(const ValueKey('confirm-ok')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('confirm-panel')), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  Future<List<bool?>> openHeld(WidgetTester tester, {required bool destructive}) async {
    final result = <bool?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result.add(
                  await showConfirmSheet(context, title: '放弃修改？', confirmLabel: '放弃', destructive: destructive),
                );
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('鼠标操作的平台：确认框打开时焦点在确认键上，按回车就确认', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final result = await openHeld(tester, destructive: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(result, [true]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台：危险的确认（删除）打开时焦点在取消上，按回车不会删', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final result = await openHeld(tester, destructive: true);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(result, [false]);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('触控的平台：还是从底部升起的面板', (tester) async {
    await open(tester, destructive: false);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.byKey(const ValueKey('confirm-panel')), findsNothing);
  });

  Future<void> openPanel(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPanelSheet<void>(context, builder: (_) => const SizedBox(height: 120, child: Text('选项'))),
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();
  }

  testWidgets('选项面板（视图选项、日志级别）：鼠标操作的平台是中间的一块小面板，触控的平台从底部升起', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1000, 800);
    addTearDown(tester.view.reset);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await openPanel(tester);
      expect(find.byType(BottomSheet), findsNothing);
      final panel = tester.getRect(find.byKey(const ValueKey('panel-dialog')));
      expect(panel.width, lessThanOrEqualTo(420));
      expect(panel.center.dx, closeTo(500, 1));
      expect(panel.bottom, lessThan(760));
      expect(find.text('选项'), findsOneWidget);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
    await tester.pumpWidget(const SizedBox());
    await openPanel(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
  });
}
