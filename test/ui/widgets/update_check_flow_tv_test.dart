import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_updater.dart';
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

class _FailingUpdater extends AppUpdater {
  @override
  Future<File> download(
    String tag, {
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async => throw const FormatException();
}

/// 启动时发现新版本的对话框。下载和安装的每一步见 app_update_dialog_test.dart。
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

    testWidgets('写新版本号；「更新」「取消」两行，打开时焦点在「更新」上', (tester) async {
      final context = await pumpApp(tester, tvLightTheme);
      final l10n = S.of(context);
      await openDialog(tester, context);

      // 两个版本号都不带 v
      expect(find.textContaining('最新版本 9.9.9，'), findsOneWidget);
      expect(find.textContaining('v9.9.9'), findsNothing);
      expect(find.byType(QrCodeView), findsNothing);
      expect(find.text(l10n.goToDownload), findsNothing, reason: '很多电视盒子没有浏览器');
      expect(find.text(l10n.cancel), findsOneWidget);

      final update = find.ancestor(of: find.text(l10n.updateNow), matching: find.byType(TvListItem));
      expect(update, findsOneWidget);
      final surface = find.descendant(of: update, matching: find.byType(TvSurface));
      expect(Focus.of(tester.element(surface)).hasFocus, isTrue);
    });

    for (final (locale, site, page) in [
      (const Locale('zh'), true, 'https://clashsing.com/docs/download/'),
      (const Locale('en'), true, 'https://clashsing.com/en/docs/download/'),
      (const Locale('zh'), false, releasesPageUrl),
    ]) {
      testWidgets('App 内更新没有成功：二维码是下载页（版本号从${site ? '下载站' : ' GitHub '}读到，$locale）', (tester) async {
        final original = AppUpdater.instance;
        AppUpdater.instance = _FailingUpdater();
        addTearDown(() => AppUpdater.instance = original);
        if (site) {
          final hook = InterceptorsWrapper(
            onRequest: (o, h) => h.resolve(Response(requestOptions: o, statusCode: 200, data: '{"tag":"v9.9.9"}')),
          );
          DioClient().dio.interceptors.insert(0, hook);
          addTearDown(() => DioClient().dio.interceptors.remove(hook));
        }
        final context = await pumpApp(tester, tvLightTheme, locale: locale);
        final l10n = S.of(context);
        await openDialog(tester, context);
        await tester.sendKeyEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
        expect(find.text(l10n.tvUpdateScanTip), findsOneWidget);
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

  testWidgets('手机上：「取消」和「更新」', (tester) async {
    final context = await pumpApp(tester, lightTheme);
    final l10n = S.of(context);
    await openDialog(tester, context);
    expect(find.text(l10n.updateNow), findsOneWidget);
    expect(find.text(l10n.cancel), findsOneWidget);
    expect(find.byType(QrCodeView), findsNothing);
  });
}
