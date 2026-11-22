import 'package:clash_sing_app/src/ui/main/destop/desktop_status.dart';
import 'package:clash_sing_app/src/ui/widgets/content_swap.dart';
import 'package:clash_sing_app/src/ui/widgets/morph_switch.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 正在淡出的那一份内容不接键盘：焦点不留在它里面，Tab 也走不进去，回车、空格触发不到它的按钮。
void main() {
  group('两种版式之间的过渡', () {
    var oldPressed = 0;
    var newPressed = 0;
    final newFocus = FocusNode();
    tearDownAll(newFocus.dispose);

    Widget page(bool second) => MaterialApp(
      home: Scaffold(
        body: MorphSwitch(
          stateKey: second,
          child: second
              ? TextButton(focusNode: newFocus, onPressed: () => newPressed++, child: const Text('新的'))
              : TextButton(autofocus: true, onPressed: () => oldPressed++, child: const Text('旧的')),
        ),
      ),
    );

    testWidgets('焦点在旧版式的按钮上、换版式：过渡途中按回车和空格，旧按钮不响应；走完以后新按钮能拿焦点', (tester) async {
      oldPressed = newPressed = 0;
      await tester.pumpWidget(page(false));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(oldPressed, 1);
      await tester.pumpWidget(page(true));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.text('旧的'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(oldPressed, 1, reason: '淡出中的旧版式不应响应回车和空格');
      // Tab 也走不进淡出中的那一份
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(oldPressed, 1, reason: 'Tab 不应走进淡出中的旧版式');
      await tester.pumpAndSettle();
      expect(find.text('旧的'), findsNothing);
      newPressed = 0;
      newFocus.requestFocus();
      await tester.pump();
      expect(newFocus.hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(newPressed, 1);
    });
  });

  /// 淡出的那一份里有一颗按钮；新的那一份没有能聚焦的东西。过渡途中按 Tab 再按回车。
  Future<int> tabIntoOutgoing(WidgetTester tester, Widget Function(Object id, Widget child) wrap) async {
    var pressed = 0;
    Widget host(Object id, Widget child) => MaterialApp(
      home: Scaffold(body: Align(alignment: Alignment.bottomLeft, child: SizedBox(width: 200, child: wrap(id, child)))),
    );
    await tester.pumpWidget(host('with-button', TextButton(onPressed: () => pressed++, child: const Text('看日志'))));
    await tester.pumpWidget(host('plain', const SizedBox(height: 20)));
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text('看日志'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('看日志'), findsNothing);
    return pressed;
  }

  testWidgets('侧栏底部那一块换掉的途中：Tab 走不进淡出的那一份，回车触发不到它的按钮', (tester) async {
    final pressed = await tabIntoOutgoing(tester, (id, child) => StatusReveal(kind: id, child: child));
    expect(pressed, 0, reason: '侧栏状态淡出的那一份不应接键盘');
  });

  testWidgets('一小块内容换掉的途中：Tab 走不进淡出的那一份，回车触发不到它的按钮', (tester) async {
    final pressed = await tabIntoOutgoing(tester, (id, child) => ContentSwap(id: id, child: child));
    expect(pressed, 0, reason: '内容淡出的那一份不应接键盘');
  });

  testWidgets('侧栏底部那一块：没有在过渡时，里面的按钮照常能用键盘走到、按回车触发', (tester) async {
    var pressed = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatusReveal(kind: 'failed', child: TextButton(onPressed: () => pressed++, child: const Text('看日志'))),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(pressed, 1);
  });
}
