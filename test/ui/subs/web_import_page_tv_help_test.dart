import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/theme/app_tone.dart';
import 'package:clash_sing_app/src/ui/subs/tv/web_import_page_tv.dart';
import 'package:clash_sing_app/src/ui/widgets/qr_code_view.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_page.dart';
import 'package:clash_sing_app/src/ui/widgets/tv/tv_scroll_text.dart';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart' show ConfigRejectedException;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'web_import_page_tv_harness.dart';

/// 电视上导入失败：旁边直接放帮助页的二维码（很多电视盒子没有浏览器），不用再按键。
void main() {
  DioException timeout() => DioException(
    requestOptions: RequestOptions(path: 'https://example.com/sub'),
    type: DioExceptionType.receiveTimeout,
  );

  testWidgets('导入失败：放对应帮助页的二维码和一句说明；焦点仍在「重试」上', (tester) async {
    final page = await pumpWebImportTv(tester, locale: const Locale('zh'));
    await page.submit(tester);
    await page.fail(tester, timeout());
    await tester.pump();
    expect(
      tester.widget<QrCodeView>(find.byType(QrCodeView)).data,
      'https://clashsing.com/docs/help/server-no-response/',
    );
    // 先读到这句话，再看到码；扫不了码时有可以手输的地址
    final code = tester.getRect(find.byType(QrCodeView));
    expect(tester.getRect(find.text('用手机扫码，查看解决办法')).bottom, lessThanOrEqualTo(code.top));
    expect(tester.getRect(find.text('或打开 clashsing.com/docs/help')).top, greaterThanOrEqualTo(code.bottom));
    // 原因是能单独成句的一句，不是半句话
    expect(find.text('连接订阅服务器超时，请检查网络后重试'), findsOneWidget);
    // 原因是这一屏最要紧的一句，不比二维码的说明弱
    final reason = tester.widget<Text>(find.text('连接订阅服务器超时，请检查网络后重试'));
    expect(reason.style!.color, AppTone.of(tester.element(find.byType(QrCodeView))).ink);
    // 坐在沙发上也要扫得出：41 格，每格 7
    expect(tester.getSize(find.byType(QrCodeView)).width, 287);
    // 和上一屏提交订阅的二维码在同一个位置，靠这句话区分：用正文色
    final tip = tester.widget<Text>(find.text('用手机扫码，查看解决办法'));
    expect(tip.style!.color, AppTone.of(tester.element(find.byType(QrCodeView))).ink);
    // 结果和二维码是一组，一起居中
    final left = tester.getRect(find.text('连接订阅服务器超时，请检查网络后重试')).left;
    expect(left, closeTo(960 - tester.getRect(find.byType(QrCodeView)).right, 60));
    expect(Focus.of(tester.element(find.text(page.l10n(tester).retry))).hasPrimaryFocus, isTrue);
  });

  for (final locale in [const Locale('zh'), const Locale('en')]) {
    testWidgets('${locale.languageCode}，2.0 倍字号：二维码不被压小，说明整个在屏幕里', (tester) async {
      final page = await pumpWebImportTv(tester, textScale: 2, locale: locale);
      await page.submit(tester);
      await page.fail(tester, timeout());
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(QrCodeView)).width, 287);
      for (final key in ['tv-import-help-tip', 'tv-import-help-address']) {
        final text = tester.getRect(find.byKey(ValueKey(key)));
        expect(text.bottom, lessThanOrEqualTo(540), reason: key);
        expect(text.right, lessThanOrEqualTo(960), reason: key);
        // 一行写完：地址折成两行就不好照着输
        expect(tester.getSize(find.byKey(ValueKey(key))).height, lessThan(16 * 1.4 * 2 * 1.5), reason: key);
      }
    });
  }

  testWidgets('证书没过：写出是哪个站点、先核对日期和时间；不叫人去关所有订阅的证书校验；有二维码', (tester) async {
    final page = await pumpWebImportTv(tester, locale: const Locale('zh'));
    await page.submit(tester);
    await page.fail(
      tester,
      DioException(
        requestOptions: RequestOptions(path: 'https://example.com/sub'),
        type: DioExceptionType.badCertificate,
      ),
    );
    await tester.pump();
    final reason = tester.widget<Text>(find.textContaining('example.com 的证书')).data!;
    expect(reason, allOf(contains('日期和时间'), contains('重试'), contains('服务商')));
    expect(find.textContaining('不安全连接'), findsNothing);
    expect(
      tester.widget<QrCodeView>(find.byType(QrCodeView)).data,
      'https://clashsing.com/docs/help/subscription-failed/',
    );
  });

  for (final (type, reason) in [
    (DioExceptionType.connectionTimeout, '连接订阅服务器超时，请检查网络后重试'),
    (DioExceptionType.connectionError, '无法连接订阅服务器，请检查网络或订阅地址'),
  ]) {
    testWidgets('$type：写「$reason」', (tester) async {
      final page = await pumpWebImportTv(tester, locale: const Locale('zh'));
      await page.submit(tester);
      await page.fail(
        tester,
        DioException(requestOptions: RequestOptions(path: 'https://example.com/sub'), type: type),
      );
      await tester.pump();
      expect(find.text(reason), findsOneWidget);
    });
  }

  for (final (error, reason) in [
    (Exception('Invalid nodes cannot be skipped: no usable proxy outbound left (skipped: node-a (ss): example)'), '订阅里没有能用的节点，请联系服务商'),
    (Exception('Invalid nodes cannot be skipped: example (skipped: node-a (ss): example)'), '节点 node-a 配置有错或不支持，请联系服务商'),
    (const ConfigRejectedException(), '订阅的配置有错，请联系服务商'),
    (const FormatException('example'), '内容不是订阅'),
  ]) {
    testWidgets('订阅自己有错的几种说要联系服务商，别的不说：$reason', (tester) async {
      final page = await pumpWebImportTv(tester, locale: const Locale('zh'));
      await page.submit(tester);
      await page.fail(tester, error);
      await tester.pump();
      expect(find.text(reason), findsOneWidget);
    });
  }

  testWidgets('读屏：失败出现时播报标题和原因（焦点直接到「重试」，不播报就听不到）', (tester) async {
    final page = await pumpWebImportTv(tester, locale: const Locale('zh'));
    await page.submit(tester);
    await page.fail(tester, timeout());
    await tester.pump();
    final node = tester.getSemantics(find.text('导入失败'));
    expect(node, isSemantics(isLiveRegion: true));
    expect(node.label, '导入失败，连接订阅服务器超时，请检查网络后重试');
  });

  testWidgets('读屏：成功时把「几秒后自动回去」一起播报', (tester) async {
    final page = await pumpWebImportTv(tester, locale: const Locale('zh'));
    await page.submit(tester);
    await page.succeed(tester, skipped: 2);
    expect(
      tester.getSemantics(find.text('导入成功')).label,
      '导入成功，跳过 2 个配置有错或不支持的节点，4 秒后自动回到上一页',
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('写库、写文件失败：帮助页没有写这种情况，不放二维码', (tester) async {
    final page = await pumpWebImportTv(tester, locale: const Locale('zh'));
    await page.submit(tester);
    await page.fail(tester, const FileSystemException('disk full'));
    await tester.pump();
    expect(find.byType(QrCodeView), findsNothing);
  });

  DioException dioError(DioExceptionType type) =>
      DioException(requestOptions: RequestOptions(path: 'https://example.com/sub'), type: type);

  RenderParagraph paragraphOf(WidgetTester tester, Finder text) =>
      tester.renderObject<RenderParagraph>(find.descendant(of: text, matching: find.byType(RichText)));

  /// 「重试」整个在屏幕里，拿着焦点
  void expectRetryFocusedOnScreen(WidgetTester tester, S l10n) {
    final rect = tester.getRect(find.widgetWithText(TvChip, l10n.retry));
    expect(rect.top >= 0 && rect.bottom <= 540, isTrue, reason: '「重试」在屏幕外面：$rect');
    expect(Focus.of(tester.element(find.text(l10n.retry))).hasPrimaryFocus, isTrue, reason: '焦点不在「重试」上');
  }

  /// 说明 [note] 一个字不少；放不下时按 ↑ 到说明上，↓ 滚到底，再按 ↓ 回到「重试」。返回能滚动的距离
  Future<double> expectNoteReadable(WidgetTester tester, S l10n, String note) async {
    expect(tester.takeException(), isNull);
    expectRetryFocusedOnScreen(tester, l10n);
    expect(paragraphOf(tester, find.text(note)).didExceedMaxLines, isFalse, reason: '说明被截断：$note');

    final scrollable = find.descendant(of: find.byType(TvScrollText), matching: find.byType(Scrollable));
    final position = tester.state<ScrollableState>(scrollable).position;
    if (position.maxScrollExtent > 0) {
      final retry = Focus.of(tester.element(find.text(l10n.retry)));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pump();
      expect(retry.hasPrimaryFocus, isFalse, reason: '按 ↑ 没有到说明上');
      for (var i = 0; i < 40 && position.pixels < position.maxScrollExtent; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(retry.hasPrimaryFocus, isFalse, reason: '还没滚到底就离开了说明');
      }
      expect(position.pixels, position.maxScrollExtent);
      // 最后一行露出来了
      expect(tester.getRect(find.text(note)).bottom, lessThanOrEqualTo(tester.getRect(scrollable).bottom));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      expectRetryFocusedOnScreen(tester, l10n);
    }
    return position.maxScrollExtent;
  }

  for (final locale in [const Locale('zh'), const Locale('en')]) {
    for (final (what, type, noteOf) in [
      ('证书没过', DioExceptionType.badCertificate, (S l10n) => l10n.tvImportCertificateFailed('example.com')),
      ('超时', DioExceptionType.receiveTimeout, (S l10n) => l10n.errSubscriptionTimeout),
      ('连不上', DioExceptionType.connectionError, (S l10n) => l10n.errSubscriptionNetworkUnreachable),
    ]) {
      testWidgets('${locale.languageCode}，2.0 倍字号，固定句子能看完：$what', (tester) async {
        final page = await pumpWebImportTv(tester, textScale: 2, locale: locale);
        await page.submit(tester);
        await page.fail(tester, dioError(type));
        await tester.pump();
        final l10n = page.l10n(tester);
        final extent = await expectNoteReadable(tester, l10n, noteOf(l10n));
        // 最长的一句：这里一定放不下，上面的滚动真的走过
        if (type == DioExceptionType.badCertificate && locale.languageCode == 'en') expect(extent, greaterThan(0));
        expect(tester.getSize(find.byType(QrCodeView)).width, 287);
        for (final key in ['tv-import-help-tip', 'tv-import-help-address']) {
          final text = tester.getRect(find.byKey(ValueKey(key)));
          expect(text.top >= 0 && text.bottom <= 540 && text.right <= 960, isTrue, reason: '$key 在屏幕外面：$text');
        }
      });
    }

    testWidgets('${locale.languageCode}，2.0 倍字号，固定句子能看完：取不到局域网地址', (tester) async {
      final page = await pumpWebImportTv(tester, textScale: 2, locale: locale);
      // 换成一个取不到局域网地址的导入页
      page.navigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      unawaited(page.navigatorKey.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => WebImportPageTv(service: _NoLanImportService())),
      ));
      await tester.pumpAndSettle();
      final l10n = page.l10n(tester);
      await expectNoteReadable(tester, l10n, l10n.webImportNoLanAddress);
      expect(find.byType(QrCodeView), findsNothing);
    });

    for (final (what, error) in [
      ('节点名', Exception('Invalid nodes cannot be skipped: example (skipped: ${'node-' * 80} (ss): example)')),
      ('原文第一行', Exception('example ' * 40)),
    ]) {
      testWidgets('${locale.languageCode}，2.0 倍字号，说明里带着没有长度限制的$what：最多五行，超出写省略号', (tester) async {
        final page = await pumpWebImportTv(tester, textScale: 2, locale: locale);
        await page.submit(tester);
        await page.fail(tester, error);
        await tester.pump();
        expect(tester.takeException(), isNull);
        final note = find.descendant(of: find.byType(TvScrollText), matching: find.byType(Text));
        final paragraph = paragraphOf(tester, note);
        expect(paragraph.didExceedMaxLines, isTrue);
        expect(paragraph.overflow, TextOverflow.ellipsis);
        // 五行：字号 16、2.0 倍、行高 1.5
        expect(paragraph.size.height, closeTo(16 * 2 * 1.5 * 5, 1));
        expectRetryFocusedOnScreen(tester, page.l10n(tester));
      });
    }
  }
}

/// 取不到局域网地址：启动直接返回 null
class _NoLanImportService extends FakeImportService {
  @override
  bool get noLanAddress => true;

  @override
  Future<Uri?> start({
    required void Function(Uri link, String? name) onSubmit,
    Duration timeout = const Duration(minutes: 5),
  }) async => null;
}
