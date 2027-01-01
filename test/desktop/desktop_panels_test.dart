import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/settings/mobile/shortcuts_sheet.dart';
import 'package:clash_sing_app/src/ui/widgets/desktop_panel.dart';
import 'package:clash_sing_app/src/ui/widgets/update_check_flow.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// 鼠标操作的平台上的小对话框都是同一种：顶条跟着压暗，圆角 18。
void main() {
  Future<BuildContext> host(
    WidgetTester tester, {
    Size size = const Size(856, 700),
    Locale locale = const Locale('zh'),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: lightTheme,
        locale: locale,
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: SizedBox.expand(key: ValueKey('home'))),
      ),
    );
    return tester.element(find.byKey(const ValueKey('home')));
  }

  void expectDesktopPanel(WidgetTester tester, Key key) {
    final material = tester.widget<Material>(find.byKey(key));
    expect((material.shape! as RoundedRectangleBorder).borderRadius, const BorderRadius.all(Radius.circular(18)));
    expect(DesktopDialogRoute.open.value, 1, reason: '顶条看这个数跟着压暗');
  }

  group('顶条压暗的那个数，对话框不管怎么没的都要还回去', () {
    testWidgets('开关很多次', (tester) async {
      final context = await host(tester);
      for (var i = 0; i < 5; i++) {
        showShortcutsSheet(context);
        await tester.pumpAndSettle();
        expect(DesktopDialogRoute.open.value, 1);
        if (i.isEven) {
          await tester.tap(find.byKey(const ValueKey('shortcuts-close')));
        } else {
          await tester.tapAt(const Offset(4, 4)); // 点外面
        }
        await tester.pumpAndSettle();
        expect(DesktopDialogRoute.open.value, 0, reason: '第 $i 次');
      }
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('开着时整棵界面换掉（没有经过关闭）', (tester) async {
      for (var i = 0; i < 2; i++) {
        final context = await host(tester);
        showShortcutsSheet(context);
        await tester.pumpAndSettle();
        expect(DesktopDialogRoute.open.value, 1);
        await tester.pumpWidget(const SizedBox());
        await tester.pump();
        expect(DesktopDialogRoute.open.value, 0, reason: '第 $i 次');
      }
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('开着时它下面的那一页被换掉', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(856, 700);
      addTearDown(tester.view.reset);
      Widget app(String page) => MaterialApp(
        theme: lightTheme,
        locale: const Locale('zh'),
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: Navigator(
          key: const ValueKey('nav'),
          pages: [MaterialPage(key: ValueKey(page), child: Scaffold(body: SizedBox.expand(key: ValueKey('in-$page'))))],
          onDidRemovePage: (_) {},
        ),
      );
      await tester.pumpWidget(app('a'));
      showDesktopDialog<void>(
        tester.element(find.byKey(const ValueKey('in-a'))),
        builder: (_) => const DesktopPanel(name: 'x', title: '标题'),
      );
      await tester.pumpAndSettle();
      expect(DesktopDialogRoute.open.value, 1);
      await tester.pumpWidget(app('b'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('in-b'), skipOffstage: false), findsOneWidget);
      if (find.byKey(const ValueKey('x-panel')).evaluate().isNotEmpty) {
        // 对话框挂在根导航器上，换里面的页不动它：点外面关掉
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const ValueKey('x-panel')), findsNothing);
      expect(DesktopDialogRoute.open.value, 0);
    }, variant: TargetPlatformVariant.desktop());
  });

  group('键盘快捷键', () {
    const panel = ValueKey('shortcuts-panel');

    testWidgets('一块桌面对话框，换页和操作分两栏；点「关闭」关掉', (tester) async {
      final context = await host(tester);
      showShortcutsSheet(context);
      await tester.pumpAndSettle();
      expectDesktopPanel(tester, panel);
      final pages = tester.getRect(find.text('换页'));
      final actions = tester.getRect(find.text('操作'));
      expect(actions.top, pages.top);
      expect(actions.left, greaterThan(pages.right));
      // 日志是侧栏的第六项，写法接着前五个
      expect(find.textContaining('6'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('shortcuts-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(panel), findsNothing);
      expect(DesktopDialogRoute.open.value, 0);
    }, variant: TargetPlatformVariant.desktop());

    testWidgets('英文界面：订阅页、规则页那两行写 Subscriptions、Rules，和侧栏同一个词', (tester) async {
      final context = await host(tester, locale: const Locale('en'));
      showShortcutsSheet(context);
      await tester.pumpAndSettle();
      expect(find.text('Subscriptions'), findsOneWidget);
      expect(find.text('Profiles'), findsNothing);
      expect(find.text('Rules'), findsOneWidget);
      expect(find.text('Append rules'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    for (final (locale, menu, speed, latency) in const [
      (Locale('zh'), '打开菜单', '测速', '测试延迟'),
      (Locale('en'), 'Open menu', 'Test', 'Test latency'),
      (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '打開選單', '測速', '測試延遲'),
    ]) {
      testWidgets('操作一栏（$locale）：最后一行写怎么用键盘打开菜单；测延迟那一行写全称（表里没有节点页的上下文）', (tester) async {
        final context = await host(tester, locale: locale);
        showShortcutsSheet(context);
        await tester.pumpAndSettle();
        expect(find.text(menu), findsOneWidget);
        expect(find.text(contextMenuShortcutLabel()), findsOneWidget);
        // 「打开菜单」在「返回上一页」那一行的后面
        expect(tester.getRect(find.text(menu)).top, greaterThan(tester.getRect(find.text(backShortcutLabel())).top));
        expect(find.text(latency), findsOneWidget);
        expect(find.text(speed), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    }

    // Mac 上滚动条平时不出现（照系统设置），要有别的样子看得出下面还有
    testWidgets('最小的窗口、macOS：放不下时下沿渐隐；Windows 有滚动条，不渐隐', (tester) async {
      final context = await host(tester, size: const Size(520, 600));
      showShortcutsSheet(context);
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byKey(panel), matching: find.byType(ShaderMask)),
        defaultTargetPlatform == TargetPlatform.macOS ? findsOneWidget : findsNothing,
      );
    }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

    // 最小的窗口里排成一栏、放不下：滚动条一直在，看得出下面还有（最后一行不会像是列表到底了）
    testWidgets('最小的窗口：放不下时滚动条一直看得到，不只在滚动、悬停时', (tester) async {
      final context = await host(tester, size: const Size(520, 600));
      showShortcutsSheet(context);
      await tester.pumpAndSettle();
      final list = find.ancestor(of: find.text('打开菜单'), matching: find.byType(Scrollable));
      expect(tester.state<ScrollableState>(list.first).position.maxScrollExtent, greaterThan(0), reason: '这个窗口里应放不下');
      final bar = find.ancestor(of: find.text('打开菜单'), matching: find.byType(Scrollbar));
      final paint = find.descendant(
        of: bar.first,
        matching: find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is ScrollbarPainter),
      );
      // 停着不动、不悬停：Windows 上滚动条也画着；Mac 上照系统的设置，默认只在滚动时出现
      await tester.pump(const Duration(seconds: 3));
      expect(
        (tester.widget<CustomPaint>(paint.first).foregroundPainter! as ScrollbarPainter).fadeoutOpacityAnimation.value,
        defaultTargetPlatform == TargetPlatform.macOS ? 0 : 1,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }, variant: const TargetPlatformVariant({TargetPlatform.windows, TargetPlatform.macOS}));

    // 滑块粗 8、离滚动区右边 2：滚动区右边要留出空白，一直显示的滑块才不压在每行最右边的键帽上
    testWidgets('最小的窗口：一直显示的滚动条不压在键帽上，键帽的位置不变', (tester) async {
      final context = await host(tester, size: const Size(520, 600));
      showShortcutsSheet(context);
      await tester.pumpAndSettle();
      final key = tester.getRect(
        find.ancestor(of: find.text(contextMenuShortcutLabel()), matching: find.byType(DecoratedBox)).first,
      );
      final list = tester.getRect(find.ancestor(of: find.text('打开菜单'), matching: find.byType(Scrollable)).first);
      expect(key.right + 10, lessThanOrEqualTo(list.right), reason: '滑块压在键帽上');
      expect(tester.getRect(find.byKey(panel)).right - key.right, 24, reason: '键帽和右下角的键右边对齐');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    for (final locale in const [Locale('zh'), Locale('en')]) {
      testWidgets('最小的窗口、1.5 倍字号（$locale）：不溢出，「关闭」在窗口里', (tester) async {
        final context = await host(tester, size: const Size(520, 600), locale: locale, textScale: 1.5);
        showShortcutsSheet(context);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byKey(const ValueKey('shortcuts-close'))).bottom, lessThan(600));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    }
  });

  group('发现新版本', () {
    late InterceptorsWrapper hook;
    setUp(() {
      hook = InterceptorsWrapper(
        onRequest: (o, h) => h.resolve(
          Response(
            requestOptions: o,
            statusCode: 302,
            headers: Headers.fromMap({
              'location': ['https://example.com/releases/tag/v9.9.9'],
            }),
          ),
        ),
      );
      DioClient().dio.interceptors.add(hook);
    });
    tearDown(() => DioClient().dio.interceptors.remove(hook));

    testWidgets('macOS：和别的确认是同一种对话框；「前往下载」打开下载页', (tester) async {
      final opened = <String>[];
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (call) async {
        if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
        return true;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, null));
      final context = await host(tester);
      unawaited(checkForUpdatesAndNotify(context, userTriggered: false));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expectDesktopPanel(tester, const ValueKey('confirm-panel'));
      // 新版本号和当前版本号一个写法：tag 开头的 v 不写出来
      expect(find.textContaining('最新版本 9.9.9，'), findsOneWidget);
      expect(find.textContaining('v9.9.9'), findsNothing);
      // 「取消」平时就有底，看得出是一颗键
      final cancel = find.descendant(
        of: find.byKey(const ValueKey('confirm-cancel')),
        matching: find.byType(Container),
      );
      expect((tester.widget<Container>(cancel.first).decoration! as ShapeDecoration).color!.a, 1);
      await tester.tap(find.text('前往下载'));
      await tester.pumpAndSettle();
      expect(opened, [releasesPageUrl]);
      expect(find.byKey(const ValueKey('confirm-panel')), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    for (final (locale, page) in const [
      (Locale('zh'), 'https://clashsing.com/docs/download/'),
      (Locale('en'), 'https://clashsing.com/en/docs/download/'),
    ]) {
      testWidgets('macOS：版本号从下载站读到：「前往下载」打开官网下载页（$locale）', (tester) async {
        // 下载站读到的版本号
        final site = InterceptorsWrapper(
          onRequest: (o, h) => h.resolve(Response(requestOptions: o, statusCode: 200, data: '{"tag":"v9.9.9"}')),
        );
        DioClient().dio.interceptors.insert(0, site);
        addTearDown(() => DioClient().dio.interceptors.remove(site));
        final opened = <String>[];
        const launcher = MethodChannel('plugins.flutter.io/url_launcher');
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (call) async {
          if (call.method == 'launch') opened.add((call.arguments as Map)['url'] as String);
          return true;
        });
        addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, null));
        final context = await host(tester, locale: locale);
        unawaited(checkForUpdatesAndNotify(context, userTriggered: false));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pumpAndSettle();
        await tester.tap(find.text(S.of(context).goToDownload));
        await tester.pumpAndSettle();
        expect(opened, [page]);
      }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
    }

    testWidgets('手机：弹出 App 内更新的对话框', (tester) async {
      final context = await host(tester, size: const Size(400, 800));
      unawaited(checkForUpdatesAndNotify(context, userTriggered: false));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });
}
