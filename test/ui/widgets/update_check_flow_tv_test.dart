import 'dart:async';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/update_checker.dart';
import 'package:clash_sing_app/src/theme/app_theme.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/update_check_flow.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/tv_mode_helper.dart';

/// 启动时发现新版本的对话框。电视上换成电视的样子：写版本号、放下载页的二维码（下载、安装要在
/// 手机或电脑上做），只有一颗「知道了」，打开时焦点就在它上面。
void main() {
  late InterceptorsWrapper hook;

  setUp(() {
    // 拦下检查更新的请求：直接回一个指向新版本的 302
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

  Future<BuildContext> pumpApp(
    WidgetTester tester,
    ThemeData theme, {
    Locale locale = const Locale('zh'),
  }) async {
    tester.view.physicalSize = const Size(960, 540);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        locale: locale,
        localizationsDelegates: S.localizationsDelegates,
        supportedLocales: S.supportedLocales,
        home: const Scaffold(body: SizedBox.expand(key: ValueKey('home'))),
      ),
    );
    return tester.element(find.byKey(const ValueKey('home')));
  }

  Future<void> openDialog(WidgetTester tester, BuildContext context) async {
    unawaited(checkForUpdatesAndNotify(context, userTriggered: false));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
  }

  group('电视上', () {
    setUp(() => setTvMode(true));
    tearDown(resetTvMode);

    testWidgets('写新版本号、扫码去下载页；只有「知道了」，打开时焦点就在它上面', (tester) async {
      final context = await pumpApp(tester, tvLightTheme);
      final l10n = S.of(context);
      await openDialog(tester, context);

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.textContaining('v9.9.9'), findsOneWidget);
      expect(find.text(l10n.tvUpdateScanTip), findsOneWidget);
      expect(tester.widget<QrCodeView>(find.byType(QrCodeView)).data, releasesPageUrl);
      expect(find.text(l10n.goToDownload), findsNothing, reason: '很多电视盒子没有浏览器');
      expect(find.text(l10n.cancel), findsNothing);

      final gotIt = find.ancestor(of: find.text(l10n.tvUpdateGotIt), matching: find.byType(TvListItem));
      expect(gotIt, findsOneWidget);
      final surface = find.descendant(of: gotIt, matching: find.byType(TvSurface));
      expect(Focus.of(tester.element(surface)).hasFocus, isTrue, reason: '打开时焦点在「知道了」上');

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });

    for (final (locale, page) in const [
      (Locale('zh'), 'https://clashsing.com/docs/download/'),
      (Locale('en'), 'https://clashsing.com/en/docs/download/'),
    ]) {
      testWidgets('版本号从官网读到：二维码是官网下载页（$locale）', (tester) async {
        // 官网读到的版本号
        final site = InterceptorsWrapper(
          onRequest: (o, h) => h.resolve(Response(requestOptions: o, statusCode: 200, data: '{"tag":"v9.9.9"}')),
        );
        DioClient().dio.interceptors.insert(0, site);
        addTearDown(() => DioClient().dio.interceptors.remove(site));
        final context = await pumpApp(tester, tvLightTheme, locale: locale);
        await openDialog(tester, context);
        expect(tester.widget<QrCodeView>(find.byType(QrCodeView)).data, page);
      });
    }

    testWidgets('按返回键关掉', (tester) async {
      final context = await pumpApp(tester, tvDarkTheme);
      await openDialog(tester, context);
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  testWidgets('手机上不变：「取消」和「前往下载」', (tester) async {
    final context = await pumpApp(tester, lightTheme);
    final l10n = S.of(context);
    await openDialog(tester, context);
    expect(find.text(l10n.goToDownload), findsOneWidget);
    expect(find.text(l10n.cancel), findsOneWidget);
    expect(find.byType(QrCodeView), findsNothing);
  });
}
