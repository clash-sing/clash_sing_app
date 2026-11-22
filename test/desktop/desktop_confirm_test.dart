import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/page_parts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  /// 打开确认框。返回的列表在确认框关掉以后才有一项：它的返回值。
  Future<List<bool?>> open(WidgetTester tester, {required bool destructive}) async {
    final result = <bool?>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result.add(
                  await showConfirmSheet(
                    context,
                    title: '删除订阅？',
                    message: '这个操作不能撤销。',
                    confirmLabel: '删除',
                    destructive: destructive,
                  ),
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
      final result = await open(tester, destructive: true);
      expect(result, isEmpty);
      expect(find.byType(BottomSheet), findsNothing);
      final panel = tester.getRect(find.byKey(const ValueKey('confirm-panel')));
      expect(panel.width, lessThanOrEqualTo(380));
      expect(panel.center.dx, closeTo(500, 1));
      expect(panel.center.dy, closeTo(400, 40));
      final ok = tester.getRect(find.byKey(const ValueKey('confirm-ok')));
      final cancel = tester.getRect(find.byKey(const ValueKey('confirm-cancel')));
      expect(ok.width, lessThan(160));
      // 两颗键的字重和别的按钮一致
      for (final k in const ['confirm-ok', 'confirm-cancel']) {
        final t = tester.widget<Text>(find.descendant(of: find.byKey(ValueKey(k)), matching: find.byType(Text)));
        expect(t.style?.fontWeight, FontWeight.w700, reason: k);
      }
      // Windows 的习惯：主动作在前，取消在最右
      expect(ok.right, lessThanOrEqualTo(cancel.left));
      expect(cancel.right, greaterThan(panel.right - 40));
      await tester.tap(find.byKey(const ValueKey('confirm-ok')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('confirm-panel')), findsNothing);
      // 危险的操作点了确认：返回的是「确认」
      expect(result, [true]);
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

  testWidgets('鼠标操作的平台：确认框对读屏是一个有名字的对话框（打开时读出标题）', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    final handle = tester.ensureSemantics();
    try {
      await openHeld(tester, destructive: true);
      final node = tester.getSemantics(find.byKey(const ValueKey('confirm-route')));
      expect(node.flagsCollection.scopesRoute, isTrue);
      expect(node.flagsCollection.namesRoute, isTrue);
      expect(node.label, contains('放弃修改？'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    } finally {
      handle.dispose();
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('鼠标操作的平台：深色下确认框有一圈细边（面和后面压暗的界面几乎同色），浅色下没有', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      for (final (theme, bordered) in [(darkTheme, true), (lightTheme, false)]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showConfirmSheet(context, title: '放弃修改？', confirmLabel: '放弃'),
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('打开'));
        await tester.pumpAndSettle();
        final panel = tester.widget<Material>(find.byKey(const ValueKey('confirm-panel')));
        final side = (panel.shape! as RoundedRectangleBorder).side;
        expect(side.style == BorderStyle.solid && side.width > 0, bordered, reason: '${theme.brightness}');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('macOS：取消在前，主动作在最右', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    try {
      final result = await openHeld(tester, destructive: false);
      final ok = tester.getRect(find.byKey(const ValueKey('confirm-ok')));
      final cancel = tester.getRect(find.byKey(const ValueKey('confirm-cancel')));
      expect(cancel.right, lessThanOrEqualTo(ok.left));
      expect(result, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      // Esc 是取消：确认框关掉，返回的不是「确认」（焦点在确认键上也一样）
      expect(find.byKey(const ValueKey('confirm-panel')), findsNothing);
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
