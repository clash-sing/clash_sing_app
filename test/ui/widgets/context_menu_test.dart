import 'dart:io';
import 'dart:math' as math;

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/widgets/context_menu.dart';
import 'package:clash_sing_app/src/ui/widgets/mobile/tiles.dart';
import 'package:clash_sing_app/src/utils/copy_text.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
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

  testWidgets('读屏：自定义操作挂在拿焦点的那一行上，不落到外面的列表；几行各是各的', (tester) async {
    final handle = tester.ensureSemantics();
    final picked = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
        supportedLocales: S.supportedLocales,
        home: Scaffold(
          body: Column(
            children: [
              for (final name in ['node-a', 'node-b'])
                Builder(
                  builder: (context) {
                    final items = [ContextMenuItem(label: '复制名称', onSelected: () => picked.add(name))];
                    return ContextMenuRegion(
                      items: items,
                      child: Pressable(
                        semanticLabel: name,
                        customSemanticsActions: contextMenuSemanticsActions(items),
                        onTap: () {},
                        child: Text(name),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    for (final name in ['node-a', 'node-b']) {
      final row = tester.getSemantics(find.widgetWithText(Pressable, name));
      final data = row.getSemanticsData();
      expect(data.label, name);
      expect(data.hasAction(SemanticsAction.tap), isTrue, reason: '应当是那一行本身的节点');
      expect(data.hasAction(SemanticsAction.customAction), isTrue);
      expect(data.customSemanticsActionIds, contains(CustomSemanticsAction.getIdentifier(const CustomSemanticsAction(label: '复制名称'))));
      row.owner!.performAction(
        row.id,
        SemanticsAction.customAction,
        CustomSemanticsAction.getIdentifier(const CustomSemanticsAction(label: '复制名称')),
      );
    }
    expect(picked, ['node-a', 'node-b']);
    // 外面的列表上没有：不会两行同名的操作互相顶掉
    final list = tester.getSemantics(find.byType(Column)).getSemanticsData();
    expect(list.hasAction(SemanticsAction.customAction), isFalse);
    handle.dispose();
  });

  test('没有菜单项时没有读屏操作', () {
    expect(contextMenuSemanticsActions(const []), isNull);
  });

  group('导航器上面还有一条（Windows 和 macOS 的窗口顶条，32 高）：菜单仍出在鼠标或这一块的位置', () {
    Widget barApp() => MaterialApp(
      theme: lightTheme,
      locale: const Locale('zh'),
      localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
      supportedLocales: S.supportedLocales,
      // 和桌面上一样：导航器整个在这一条下面
      builder: (context, child) => Column(
        children: [
          const SizedBox(height: 32),
          Expanded(child: child!),
        ],
      ),
      home: Scaffold(
        body: Center(
          child: ContextMenuRegion(
            items: [ContextMenuItem(label: '复制名称', onSelected: () {})],
            child: TextButton(autofocus: true, onPressed: () {}, child: const Text('target')),
          ),
        ),
      ),
    );

    /// 菜单第一项的左上角。
    Offset menuTopLeft(WidgetTester tester) => tester.getRect(find.byType(PopupMenuItem<int>).first).topLeft;

    testWidgets('右键点：菜单的左上角就在鼠标那里（只隔菜单自己的内边距）', (tester) async {
      await tester.pumpWidget(barApp());
      final at = tester.getCenter(find.text('target'));
      await tester.tapAt(at, buttons: kSecondaryButton);
      await tester.pumpAndSettle();
      final menu = menuTopLeft(tester);
      expect(menu.dy - at.dy, inInclusiveRange(0, 12));
      expect(menu.dx - at.dx, inInclusiveRange(0, 12));
    });

    testWidgets('键盘打开（Shift+F10）：菜单出在这一块的中间', (tester) async {
      await tester.pumpWidget(barApp());
      await tester.pump();
      final at = tester.getCenter(find.byType(TextButton));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.f10);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pumpAndSettle();
      expect(menuTopLeft(tester).dy - at.dy, inInclusiveRange(0, 12));
    });
  });

  testWidgets('比窗口还高的菜单：一打开，打勾的那一项就看得见；没有打勾的从头列起', (tester) async {
    var checked = 50;
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMenuBelow(context, [
                for (var i = 0; i < 60; i++) ContextMenuItem(label: '示例组$i', checked: i == checked, onSelected: () {}),
              ]),
              child: const Text('target'),
            ),
          ),
        ),
      ),
    );
    final screen = tester.getRect(find.byType(Scaffold));
    bool shown(int i) {
      final item = tester.getRect(find.text('示例组$i'));
      return screen.contains(item.topLeft) && screen.contains(item.bottomRight);
    }

    for (final (at, first) in [(50, false), (59, false), (1, true), (-1, true)]) {
      checked = at;
      await tester.tap(find.text('target'));
      await tester.pumpAndSettle();
      expect(shown(math.max(at, 0)), isTrue, reason: '打勾的是第 $at 项');
      expect(shown(0), first, reason: '打勾的是第 $at 项');
      await tester.tapAt(const Offset(790, 5));
      await tester.pumpAndSettle();
    }
  }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.android}));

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

  group('名字后面带说明的菜单', () {
    final windows = TargetPlatformVariant.only(TargetPlatform.windows);

    // 测试默认的字体每个字一样宽，量不出放不放得下：装上真实的 Roboto Flex 再量
    setUpAll(() async {
      final loader = FontLoader('RobotoFlex');
      for (final weight in [400, 500, 600, 700, 800]) {
        final bytes = File('assets/fonts/RobotoFlex-$weight.ttf').readAsBytesSync();
        loader.addFont(Future.value(ByteData.sublistView(bytes)));
      }
      await loader.load();
    });

    /// 英文界面，窗口宽 [width]、字号 [scale] 倍，打开「匹配方式」的菜单；返回每种类型的名字和说明。
    Future<List<(String, String)>> open(
      WidgetTester tester, {
      required double width,
      double scale = 1,
      List<(String, String)>? items,
    }) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = Size(width, 900);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      late BuildContext anchor;
      await tester.pumpWidget(
        MaterialApp(
          theme: lightTheme,
          locale: const Locale('en'),
          localizationsDelegates: [S.delegate, ...GlobalMaterialLocalizations.delegates],
          supportedLocales: S.supportedLocales,
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Builder(
                builder: (context) {
                  anchor = context;
                  return const SizedBox(width: double.infinity, height: 48);
                },
              ),
            ),
          ),
        ),
      );
      final rows =
          items ?? [for (final rule in RuleRegistry.selectable) (rule.getLabel(anchor), rule.getDesc(anchor))];
      showMenuBelow(anchor, alignEnd: true, [
        for (final (label, note) in rows)
          ContextMenuItem(label: label, note: note, checked: false, onSelected: () {}),
      ]);
      await tester.pumpAndSettle();
      return rows;
    }

    /// 这段文字是不是整段都画出来了（没有被省略号截断）。
    void expectFull(WidgetTester tester, String text) {
      final found = find.descendant(of: find.byType(PopupMenuItem<int>), matching: find.text(text));
      expect(found, findsWidgets);
      for (final p in tester.renderObjectList<RenderParagraph>(found)) {
        expect(p.didExceedMaxLines, isFalse, reason: '「$text」被截断，只有 ${p.size.width} 宽');
      }
    }

    testWidgets('英文、默认字号：名字和说明都看得全，菜单右边和那一行对齐', (tester) async {
      for (final (label, note) in await open(tester, width: 856)) {
        expectFull(tester, label);
        expectFull(tester, note);
      }
      expect(tester.getRect(find.byType(PopupMenuItem<int>).first).right, 856 - 14);
    }, variant: windows);

    testWidgets('名字短、说明长：说明用得上名字没占的地方，不会旁边空着却被截断', (tester) async {
      const item = ('System Proxy', 'Only apps that use the system proxy settings');
      await open(tester, width: 856, items: [item]);
      expectFull(tester, item.$1);
      expectFull(tester, item.$2);
    }, variant: windows);

    testWidgets('说明小一号、颜色淡：和旁边的名字分得开', (tester) async {
      final (label, note) = (await open(tester, width: 856)).first;
      TextStyle style(String text) => tester
          .renderObject<RenderParagraph>(
            find.descendant(of: find.byType(PopupMenuItem<int>), matching: find.text(text)).first,
          )
          .text
          .style!;
      expect(style(note).fontSize, lessThan(style(label).fontSize!));
      expect(style(note).color, isNot(style(label).color));
    }, variant: windows);

    testWidgets('字号 1.5 倍：菜单跟着变宽，名字看得全', (tester) async {
      for (final (label, _) in await open(tester, width: 856, scale: 1.5)) {
        expectFull(tester, label);
      }
    }, variant: windows);

    testWidgets('字号 1.5 倍、最窄的窗口：不溢出', (tester) async {
      await open(tester, width: 400, scale: 1.5);
      expect(tester.takeException(), isNull);
      expect(tester.getRect(find.byType(PopupMenuItem<int>).first).left, greaterThanOrEqualTo(0));
    }, variant: windows);

    testWidgets('没有说明的菜单：最宽仍是 280', (tester) async {
      await tester.pumpWidget(app());
      showContextMenuAt(tester.element(find.text('target')), const Offset(40, 40), [
        ContextMenuItem(label: 'node-a ' * 20, onSelected: () {}),
      ]);
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(PopupMenuItem<int>)).width, 280);
    });
  });

  testWidgets('菜单开着时那一项换了位置、被重建：关上时照样通知', (tester) async {
    final seen = <bool>[];
    Widget page(Key key) => MaterialApp(
      theme: lightTheme,
      home: Scaffold(
        body: Center(
          child: ContextMenuRegion(
            key: key,
            items: [ContextMenuItem(label: '复制名称', onSelected: () {})],
            onOpenChanged: seen.add,
            child: const Text('target'),
          ),
        ),
      ),
    );
    await tester.pumpWidget(page(const ValueKey(1)));
    await tester.tap(find.text('target'), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
    await tester.pumpWidget(page(const ValueKey(2)));
    expect(seen, [true]);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(seen, [true, false]);
  });
}
