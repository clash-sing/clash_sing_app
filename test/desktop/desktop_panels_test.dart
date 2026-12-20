import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/desktop/desktop_dialog_page.dart';
import 'package:clash_sing_app/src/desktop/desktop_shortcuts.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/ui/settings/mobile/shortcuts_sheet.dart';
import 'package:clash_sing_app/src/ui/widgets/update_check_flow.dart';
import 'package:dio/dio.dart';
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

    testWidgets('英文界面：订阅页那一行写 Subscriptions，和侧栏同一个词', (tester) async {
      final context = await host(tester, locale: const Locale('en'));
      showShortcutsSheet(context);
      await tester.pumpAndSettle();
      expect(find.text('Subscriptions'), findsOneWidget);
      expect(find.text('Profiles'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    for (final (locale, menu, speed, latency) in const [
      (Locale('zh'), '打开菜单', '测速', '测试延迟'),
      (Locale('en'), 'Open menu', 'Test', 'Test latency'),
      (Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'), '打開選單', '測速', '測試延遲'),
    ]) {
      testWidgets('操作一栏（$locale）：最后一行写怎么用键盘打开菜单；测延迟那一行和节点页的按钮同一个词', (tester) async {
        final context = await host(tester, locale: locale);
        showShortcutsSheet(context);
        await tester.pumpAndSettle();
        expect(find.text(menu), findsOneWidget);
        expect(find.text(contextMenuShortcutLabel()), findsOneWidget);
        // 「打开菜单」在「返回上一页」那一行（Esc）的后面
        expect(tester.getRect(find.text(menu)).top, greaterThan(tester.getRect(find.text('Esc')).top));
        expect(find.text(speed), findsOneWidget);
        expect(find.text(latency), findsNothing);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
    }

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

    testWidgets('桌面：和别的确认是同一种对话框；「前往下载」打开下载页', (tester) async {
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
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

    testWidgets('手机：仍是原来的对话框', (tester) async {
      final context = await host(tester, size: const Size(400, 800));
      unawaited(checkForUpdatesAndNotify(context, userTriggered: false));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });
}
