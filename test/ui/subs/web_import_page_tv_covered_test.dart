import 'dart:async';

import 'package:clash_sing_app/src/ui/subs/tv/web_import_page_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'web_import_page_tv_harness.dart';

/// 导入页的结果态被对话框盖住（例如发现新版本）：开着时焦点留在对话框里；关掉以后
/// 「完成」「重试」拿到焦点，成功态重新计时再自动返回。
void main() {
  const dialogButton = ValueKey('示例对话框的按钮');

  Future<void> openDialog(WidgetTester tester, WebImportTvHarness page) async {
    unawaited(showDialog<void>(
      context: page.navigatorKey.currentContext!,
      builder: (context) => AlertDialog(
        content: const Text('示例对话框'),
        actions: [
          TextButton(
            key: dialogButton,
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  bool focusIn(WidgetTester tester, Finder finder) {
    final target = tester.element(finder);
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null) return false;
    var hit = identical(focused, target);
    focused.visitAncestorElements((e) {
      hit = hit || identical(e, target);
      return !hit;
    });
    return hit;
  }

  void expectDialogFocused(WidgetTester tester) =>
      expect(focusIn(tester, find.byKey(dialogButton)), isTrue, reason: '焦点离开了对话框');

  void expectChipFocused(WidgetTester tester, String label) =>
      expect(focusIn(tester, find.widgetWithText(TvChip, label)), isTrue, reason: '对话框关掉以后「$label」没有焦点');

  /// 在对话框的按钮上按确认键，把它关掉
  Future<void> closeDialog(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(dialogButton), findsNothing);
  }

  /// 走 [total] 那么久，每 100 毫秒一帧
  Future<void> run(WidgetTester tester, Duration total) async {
    for (var t = Duration.zero; t < total; t += const Duration(milliseconds: 100)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  final importPage = find.byType(WebImportPageTv);

  group('成功态', () {
    for (final before in [true, false]) {
      testWidgets('对话框在进入${before ? '之前' : '之后'}打开，开了超过 4 秒：关掉后「完成」拿到焦点，停 4 秒再返回', (tester) async {
        final page = await pumpWebImportTv(tester);
        final l10n = page.l10n(tester);
        await page.submit(tester);
        if (before) await openDialog(tester, page);
        await page.succeed(tester);
        if (!before) await openDialog(tester, page);
        for (var i = 0; i < 6; i++) {
          await run(tester, const Duration(seconds: 1));
          expectDialogFocused(tester);
          expect(importPage, findsOneWidget);
        }
        expect(page.service.isRunning, isFalse);

        await closeDialog(tester);
        expectChipFocused(tester, l10n.tvImportDone);
        await run(tester, const Duration(milliseconds: 3400));
        expect(importPage, findsOneWidget, reason: '成功页没有停够 4 秒');
        await run(tester, const Duration(seconds: 1));
        expect(importPage, findsNothing, reason: '对话框关掉以后没有自动返回');
        expect(find.byKey(openerKey), findsOneWidget);
      });
    }

    testWidgets('还没到自动返回的时间就关掉对话框：重新停 4 秒，只退一页', (tester) async {
      final page = await pumpWebImportTv(tester);
      await page.submit(tester);
      await page.succeed(tester);
      await openDialog(tester, page);
      await run(tester, const Duration(seconds: 2));
      await closeDialog(tester);
      expectChipFocused(tester, page.l10n(tester).tvImportDone);
      await run(tester, const Duration(milliseconds: 3400));
      expect(importPage, findsOneWidget, reason: '成功页没有停够 4 秒');
      await run(tester, const Duration(seconds: 1));
      expect(importPage, findsNothing);
      await run(tester, const Duration(seconds: 5));
      expect(find.byKey(openerKey), findsOneWidget);
    });

    testWidgets('服务还没关时就关掉对话框：自动返回只计一次，服务照常关', (tester) async {
      final page = await pumpWebImportTv(tester);
      await page.submit(tester);
      await openDialog(tester, page);
      await page.succeed(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump();
      expect(page.service.isRunning, isTrue);
      await run(tester, const Duration(milliseconds: 400));
      expect(page.service.isRunning, isFalse);
      expectChipFocused(tester, page.l10n(tester).tvImportDone);
      await run(tester, const Duration(milliseconds: 3400));
      expect(importPage, findsOneWidget);
      await run(tester, const Duration(seconds: 6));
      expect(importPage, findsNothing);
      expect(find.byKey(openerKey), findsOneWidget);
    });

    testWidgets('关掉对话框以后按返回键离开：退出途中和离开以后都不再多退一页', (tester) async {
      final page = await pumpWebImportTv(tester);
      await page.submit(tester);
      await page.succeed(tester);
      await openDialog(tester, page);
      await run(tester, const Duration(seconds: 5));
      await closeDialog(tester);
      await run(tester, const Duration(milliseconds: 3600));
      await tester.binding.handlePopRoute();
      await run(tester, const Duration(seconds: 6));
      expect(importPage, findsNothing);
      expect(find.byKey(openerKey), findsOneWidget);
    });

    testWidgets('叠着两个对话框：只关掉上面那个时不抢焦点、不返回', (tester) async {
      final page = await pumpWebImportTv(tester);
      await page.submit(tester);
      await openDialog(tester, page);
      await page.succeed(tester);
      unawaited(page.navigatorKey.currentState!.push(DialogRoute<void>(
        context: page.navigatorKey.currentContext!,
        builder: (_) => const AlertDialog(content: Text('上面的对话框')),
      )));
      await run(tester, const Duration(seconds: 1));
      page.navigatorKey.currentState!.pop();
      await run(tester, const Duration(seconds: 6));
      expectDialogFocused(tester);
      expect(importPage, findsOneWidget);
    });
  });

  for (final timeout in [false, true]) {
    group(timeout ? '超时态' : '失败态', () {
      for (final before in [true, false]) {
        testWidgets('对话框在进入${before ? '之前' : '之后'}打开：关掉后「重试」拿到焦点，按确认键开始新一轮', (tester) async {
          final page = await pumpWebImportTv(tester);
          final l10n = page.l10n(tester);
          if (before) await openDialog(tester, page);
          if (timeout) {
            await tester.pump(const Duration(minutes: 5));
            await tester.pump();
            expect(find.text(l10n.webImportTimeout), findsOneWidget);
          } else {
            await page.submit(tester);
            await page.fail(tester, TimeoutException('example'));
          }
          if (!before) await openDialog(tester, page);
          await run(tester, const Duration(seconds: 5));
          expectDialogFocused(tester);

          await closeDialog(tester);
          expectChipFocused(tester, l10n.retry);
          await run(tester, const Duration(seconds: 5));
          expect(importPage, findsOneWidget);
          await tester.sendKeyEvent(LogicalKeyboardKey.select);
          await tester.pump();
          await tester.pump();
          expect(find.byKey(const ValueKey('tv-import-url')), findsOneWidget);
          // 新的一轮里没有旧的计时：等待态一直在
          await run(tester, const Duration(seconds: 6));
          expect(find.byKey(const ValueKey('tv-import-url')), findsOneWidget);
        });
      }
    });
  }
}
