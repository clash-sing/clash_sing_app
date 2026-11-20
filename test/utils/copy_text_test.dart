import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 右键复制：节点名、出口 IP 这些左键已经有别的用处的地方。
void main() {
  late List<String> copied;

  setUp(() {
    copied = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Widget app(String? text, {VoidCallback? onTap}) => MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: S.supportedLocales,
    home: Scaffold(
      body: Center(
        child: CopyOnSecondaryTap(
          text: text,
          child: GestureDetector(onTap: onTap, child: const SizedBox(width: 120, height: 48, child: Text('target'))),
        ),
      ),
    ),
  );

  testWidgets('右键点：文字进了剪贴板，提示「已复制」', (tester) async {
    await tester.pumpWidget(app('node-a'));
    await tester.tap(find.text('target'), buttons: kSecondaryButton);
    await tester.pump();
    expect(copied, ['node-a']);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('已复制'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('左键点：照常做原来的事，不复制', (tester) async {
    var taps = 0;
    await tester.pumpWidget(app('node-a', onTap: () => taps++));
    await tester.tap(find.text('target'));
    await tester.pump();
    expect(taps, 1);
    expect(copied, isEmpty);
  });

  testWidgets('没有内容（被遮蔽、还没取到）：右键不复制', (tester) async {
    await tester.pumpWidget(app(null));
    await tester.tap(find.text('target'), buttons: kSecondaryButton);
    await tester.pump();
    expect(copied, isEmpty);
  });
}
