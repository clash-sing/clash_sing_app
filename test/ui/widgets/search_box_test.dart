import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/main/mobile/connection_phase.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/search_box.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 搜索框的键盘：回车提交，向下走进结果，Esc 先清空再放掉焦点。
void main() {
  late TextEditingController controller;
  late List<String> changes;
  var submitted = 0, down = 0, escapedOut = 0;

  Future<void> pump(WidgetTester tester, {double textScale = 1}) async {
    controller = TextEditingController();
    addTearDown(controller.dispose);
    changes = [];
    submitted = down = escapedOut = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            // 外面还有一层听 Esc 的（应用里是「返回上一页」）：搜索框处理了就不该传到这里
            body: Focus(
              canRequestFocus: false,
              onKeyEvent: (_, event) {
                if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) escapedOut++;
                return KeyEventResult.ignored;
              },
              child: Center(
                child: SizedBox(
                  width: 300,
                  child: SearchBox(
                    controller: controller,
                    hint: 'search',
                    onChanged: changes.add,
                    onSubmitted: () => submitted++,
                    onArrowDown: () => down++,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('回车提交；向下键回调', (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField), 'node');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    expect(down, 1);
    // 回车以后输入框按系统的做法放掉焦点，所以放在后面测
    await tester.testTextInput.receiveAction(TextInputAction.search);
    expect(submitted, 1);
  });

  testWidgets('Esc：有字先清空（焦点还在），再按一次放掉焦点；两次都不传到外面', (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField), 'node');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(controller.text, '');
    expect(changes.last, '');
    expect(tester.widget<TextField>(find.byType(TextField)).focusNode?.hasFocus ?? FocusManager.instance.primaryFocus != null, isTrue);
    expect(find.byType(EditableText), findsOneWidget);
    final hadFocus = tester.state<EditableTextState>(find.byType(EditableText)).widget.focusNode.hasFocus;
    expect(hadFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(tester.state<EditableTextState>(find.byType(EditableText)).widget.focusNode.hasFocus, isFalse);
    expect(escapedOut, 0);
  });

  testWidgets('系统字号放大到 1.6 倍：搜索框跟着长高，字不被裁', (tester) async {
    await pump(tester);
    final normal = tester.getSize(find.byType(TextField)).height;
    await pump(tester, textScale: 1.6);
    await tester.enterText(find.byType(TextField), 'node');
    await tester.pump();
    expect(tester.getSize(find.byType(TextField)).height, greaterThan(normal));
    expect(tester.takeException(), isNull);
  });

  testWidgets('高度：手机 44，带侧栏的触控框架里 48', (tester) async {
    await pump(tester);
    expect(tester.getSize(find.byType(SearchBox)).height, 44);
    final box = SearchBox(controller: controller, hint: 'search', onChanged: (_) {});
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: DesktopShellScope(child: Scaffold(body: Center(child: SizedBox(width: 300, child: box)))),
      ),
    );
    expect(tester.getSize(find.byType(SearchBox)).height, 48);
  });

  // 占位字是粗体时看着像已经填好的值。桌面上和别处的输入框一样用常规字重；手机不变
  testWidgets('桌面上占位字是常规字重，输入的字是粗体', (tester) async {
    await pump(tester);
    final hint = DefaultTextStyle.of(tester.element(find.text('search'))).style.merge(
      tester.widget<Text>(find.text('search')).style,
    );
    expect(hint.fontWeight, FontWeight.w400);
    await tester.enterText(find.byType(TextField), 'node');
    await tester.pump();
    expect(tester.widget<EditableText>(find.byType(EditableText)).style.fontWeight, FontWeight.w600);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

  testWidgets('手机上占位字的字重不变', (tester) async {
    await pump(tester);
    final hint = DefaultTextStyle.of(tester.element(find.text('search'))).style.merge(
      tester.widget<Text>(find.text('search')).style,
    );
    expect(hint.fontWeight, FontWeight.w600);
  }, variant: const TargetPlatformVariant({TargetPlatform.android}));
}
