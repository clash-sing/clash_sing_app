import 'package:clash_sing_app/src/ui/widgets/esc_to_back.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 桌面上按 Esc 返回上一页：二级页面（添加订阅、全局设置等）没有别的键盘出口。
void main() {
  final navigatorKey = GlobalKey<NavigatorState>();

  Widget app({bool blockPop = false}) => MaterialApp(
    navigatorKey: navigatorKey,
    builder: (context, child) => EscToBack(navigatorKey: navigatorKey, child: child!),
    home: Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PopScope(
                canPop: !blockPop,
                child: const Scaffold(body: Center(child: Text('second'))),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );

  testWidgets('在二级页面按 Esc：回到上一页', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('second'), findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('页面不让返回时（保存中），Esc 也不返回', (tester) async {
    await tester.pumpWidget(app(blockPop: true));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
  });

  testWidgets('在第一页按 Esc：什么都不发生（不退出应用）', (tester) async {
    await tester.pumpWidget(app());
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('开着对话框时按 Esc：只关对话框，页面不动', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    showDialog<void>(context: navigatorKey.currentContext!, builder: (_) => const AlertDialog(title: Text('dialog')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('dialog'), findsNothing);
    expect(find.text('second'), findsOneWidget);
  });

  testWidgets('开着一个不让点外面关掉的对话框（正在执行的操作）：Esc 也不关它', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigatorKey,
        builder: (context, child) => EscToBack(navigatorKey: navigatorKey, child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                barrierDismissible: false,
                builder: (_) => const AlertDialog(content: Text('working')),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('working'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('working'), findsOneWidget);
  });
}
