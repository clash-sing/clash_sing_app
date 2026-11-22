import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 右键菜单：鼠标右键、键盘（菜单键、Shift+F10）、读屏的自定义操作，打开的是同一份。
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

  Widget app({bool withItems = true, VoidCallback? onTap}) => MaterialApp(
    theme: lightTheme,
    locale: const Locale('zh'),
    localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
    supportedLocales: S.supportedLocales,
    home: Scaffold(
      body: Center(
        child: Builder(
          builder: (context) => ContextMenuRegion(
            items: [
              if (withItems) ContextMenuItem(label: '复制名称', onSelected: () => copyText(context, 'node-a')),
            ],
            child: TextButton(autofocus: true, onPressed: onTap ?? () {}, child: const Text('target')),
          ),
        ),
      ),
    ),
  );

  testWidgets('右键点：出菜单；选「复制名称」，文字进了剪贴板并提示「已复制」', (tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('target'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.text('复制名称'), findsOneWidget);
    expect(copied, isEmpty, reason: '只是出菜单，还没复制');
    await tester.tap(find.text('复制名称'));
    await tester.pumpAndSettle();
    expect(copied, ['node-a']);
    expect(find.text('已复制'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('左键点：照常做原来的事，不出菜单', (tester) async {
    var taps = 0;
    await tester.pumpWidget(app(onTap: () => taps++));
    await tester.tap(find.text('target'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.text('复制名称'), findsNothing);
  });

  testWidgets('键盘：焦点在里面时按 Shift+F10 或菜单键，出同一份菜单', (tester) async {
    for (final open in [
      () async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.f10);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      },
      () => tester.sendKeyEvent(LogicalKeyboardKey.contextMenu),
    ]) {
      await tester.pumpWidget(app());
      await tester.pump();
      await open();
      await tester.pumpAndSettle();
      expect(find.text('复制名称'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('读屏：每一项是一个自定义操作', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    await tester.pump();
    final node = tester.getSemantics(find.byType(ContextMenuRegion));
    final data = node.getSemanticsData();
    expect(data.customSemanticsActionIds, isNotEmpty);
    handle.dispose();
  });

  testWidgets('没有菜单项（内容被遮蔽、还没取到）：右键什么都不出', (tester) async {
    await tester.pumpWidget(app(withItems: false));
    await tester.tap(find.text('target'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuItem<int>), findsNothing);
  });

  testWidgets('菜单开在最外层的导航器上：它开着的时候，下面那一页不再是「最上面的一页」', (tester) async {
    final rootKey = GlobalKey<NavigatorState>();
    late BuildContext inner;
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: rootKey,
        home: Scaffold(
          // 一个嵌套的导航器：桌面主框架里每一页都在自己的分支导航器里
          body: Navigator(
            onGenerateRoute: (_) => MaterialPageRoute<void>(
              builder: (context) {
                inner = context;
                return const Center(child: Text('page'));
              },
            ),
          ),
        ),
      ),
    );
    final root = rootKey.currentState!;
    Route<dynamic>? top() {
      Route<dynamic>? r;
      root.popUntil((route) {
        r = route;
        return true;
      });
      return r;
    }

    final before = top();
    showContextMenuAt(inner, const Offset(40, 40), [ContextMenuItem(label: '复制', onSelected: () {})]);
    await tester.pumpAndSettle();
    expect(find.text('复制'), findsOneWidget);
    expect(top(), isNot(same(before)), reason: '菜单没有开在最外层的导航器上');
  });
}
