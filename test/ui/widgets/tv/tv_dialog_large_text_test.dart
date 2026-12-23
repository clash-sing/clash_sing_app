import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/common/app_updater.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:clash_sing_app/src/theme/app_theme_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_card.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_focus.dart';
import 'package:clash_sing_app/src/ui/widgets/update_check_flow.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../helpers/tv_mode_helper.dart';

class _NotAllowedUpdater extends AppUpdater {
  @override
  Future<File> download(
    String tag, {
    required void Function(int received, int total) onProgress,
    CancelToken? cancelToken,
  }) async => File('new.apk');

  @override
  Future<bool> canInstall() async => false;
}

/// 字号放大到系统最大的 2 倍：电视的对话框里文字放不下时文字自己滚动，按钮一直露着、按得到。
void main() {
  late InterceptorsWrapper hook;
  setUp(() async {
    await setTvMode(true);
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
  tearDown(() {
    DioClient().dio.interceptors.remove(hook);
    resetTvMode();
  });

  const up = LogicalKeyboardKey.arrowUp;
  const down = LogicalKeyboardKey.arrowDown;
  const screen = Rect.fromLTWH(0, 0, 960, 540);

  Future<void> openUpdate(WidgetTester tester, double scale, Locale locale) async {
    tester.view.physicalSize = screen.size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(
      theme: tvLightTheme,
      locale: locale,
      localizationsDelegates: S.localizationsDelegates,
      supportedLocales: S.supportedLocales,
      home: const Scaffold(body: SizedBox.expand(key: ValueKey('home'))),
    ));
    unawaited(checkForUpdatesAndNotify(tester.element(find.byKey(const ValueKey('home'))), userTriggered: false));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpAndSettle();
  }

  /// 对话框里的文字那一块；[text] 现在看得见（整行在滚动区域里）
  void expectTextShown(WidgetTester tester, String text) {
    final line = find.text(text);
    final viewport = tester.getRect(find.ancestor(of: line, matching: find.byType(Scrollable)).first);
    expect(tester.getRect(line).bottom, lessThanOrEqualTo(viewport.bottom + 0.01), reason: '「$text」的末尾没有露出来');
  }

  bool buttonFocused(WidgetTester tester) => Focus.of(
    tester.element(find.descendant(of: find.byType(TvListItem), matching: find.byType(TvSurface)).first),
  ).hasPrimaryFocus;

  for (final scale in [1.0, 1.3, 2.0]) {
    for (final locale in S.supportedLocales) {
      testWidgets('更新对话框，$scale 倍字号，$locale：按钮整个在对话框里，拿着焦点', (tester) async {
        await openUpdate(tester, scale, locale);
        expect(tester.takeException(), isNull);
        final dialog = tester.getRect(
          find.descendant(of: find.byType(AlertDialog), matching: find.byType(Material)).first,
        );
        final button = tester.getRect(find.byType(TvListItem).last);
        expect(screen.top <= dialog.top && dialog.bottom <= screen.bottom, isTrue, reason: '$dialog');
        expect(button.bottom, lessThanOrEqualTo(dialog.bottom), reason: '$button 不在 $dialog 里');
        expect(buttonFocused(tester), isTrue);
      });
    }
  }

  testWidgets('文字放不下：从按钮按 ↑ 到文字上，↑↓ 滚动看完，再按 ↓ 回到按钮', (tester) async {
    // 字最多的一步：说明为什么要允许安装应用
    final original = AppUpdater.instance;
    AppUpdater.instance = _NotAllowedUpdater();
    addTearDown(() => AppUpdater.instance = original);
    await openUpdate(tester, 2, const Locale('en'));
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    final tip = S.of(tester.element(find.byType(AlertDialog))).updateAllowInstallMessage;

    await tester.sendKeyEvent(up);
    await tester.pumpAndSettle();
    expect(buttonFocused(tester), isFalse);
    for (var i = 0; i < 10 && !buttonFocused(tester); i++) {
      await tester.sendKeyEvent(down);
      await tester.pumpAndSettle();
    }
    expectTextShown(tester, tip);
    expect(buttonFocused(tester), isTrue);
  });

  testWidgets('文字放得下：文字不拿焦点，在按钮上按 ↑ 停住', (tester) async {
    await openUpdate(tester, 1, const Locale('zh'));
    await tester.sendKeyEvent(up);
    await tester.pumpAndSettle();
    expect(buttonFocused(tester), isTrue);
  });
}
