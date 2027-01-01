import 'package:clash_sing_app/src/desktop/mac_desktop_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Mac 菜单栏「编辑」里的几项：点了要作用在正在编辑的输入框上（「拷贝」用系统自己的，不经过这里）。
void main() {
  late String clipboard;

  setUp(() {
    clipboard = 'old';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        switch (call.method) {
          case 'Clipboard.setData':
            clipboard = (call.arguments as Map)['text'] as String;
          case 'Clipboard.getData':
            return {'text': clipboard};
          case 'Clipboard.hasStrings':
            return {'value': clipboard.isNotEmpty};
        }
        return null;
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
  });

  Future<TextEditingController> pump(WidgetTester tester, {bool focus = true}) async {
    final text = TextEditingController(text: 'abc def');
    addTearDown(text.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: TextField(controller: text, autofocus: focus)),
      ),
    );
    await tester.pump();
    text.selection = const TextSelection(baseOffset: 0, extentOffset: 3);
    await tester.pump();
    return text;
  }

  Future<void> choose(WidgetTester tester, String item) async {
    await MacDesktopChannel.instance.handleCall(MethodCall('onEditMenu', item));
    // 撤销历史隔一会儿才记一次
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('剪切：选中的文字进剪贴板，并从输入框里删掉', (tester) async {
    final text = await pump(tester);
    await choose(tester, 'cut');
    expect(clipboard, 'abc');
    expect(text.text, ' def');
  });

  testWidgets('粘贴：换掉选中的文字', (tester) async {
    final text = await pump(tester);
    await choose(tester, 'paste');
    expect(text.text, 'old def');
  });

  testWidgets('删除：只删掉选中的文字，不动剪贴板', (tester) async {
    final text = await pump(tester);
    await choose(tester, 'delete');
    expect(text.text, ' def');
    expect(clipboard, 'old');
  });

  testWidgets('全选', (tester) async {
    final text = await pump(tester);
    await choose(tester, 'selectAll');
    expect(text.selection, const TextSelection(baseOffset: 0, extentOffset: 7));
  });

  testWidgets('撤销和重做', (tester) async {
    final text = await pump(tester);
    await tester.pump(const Duration(seconds: 1));
    await choose(tester, 'delete');
    expect(text.text, ' def');
    await choose(tester, 'undo');
    expect(text.text, 'abc def');
    await choose(tester, 'redo');
    expect(text.text, ' def');
  });

  testWidgets('没有在编辑输入框时什么都不做', (tester) async {
    final text = await pump(tester, focus: false);
    for (final item in ['cut', 'paste', 'delete', 'selectAll', 'undo', 'redo']) {
      await choose(tester, item);
    }
    expect(text.text, 'abc def');
    expect(clipboard, 'old');
    expect(tester.takeException(), isNull);
  });
}
