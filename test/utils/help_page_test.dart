import 'dart:ui';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/utils/help_page.dart';
import 'package:clash_sing_app/src/utils/problem_text.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// 订阅失败的每一类打开官网的哪一页。
void main() {
  const zh = Locale('zh');
  String? page(SyncFailure? failure, {String link = 'https://example.com/sub', Locale locale = zh}) =>
      subscriptionHelpUrl(locale, failure, link: link);

  test('超时、连不上服务器：打开「订阅超时」页', () {
    for (final failure in [SyncFailure.timeout, SyncFailure.unreachable]) {
      expect(page(failure), 'https://clashsing.com/docs/help/server-no-response/', reason: '$failure');
    }
  });

  test('填的是单个节点，或者内容不像链接：打开「这不像订阅链接」页，不管报的是哪一类', () {
    const url = 'https://clashsing.com/docs/help/not-a-subscription-link/';
    expect(page(SyncFailure.nodeLink, link: 'ss://example'), url);
    expect(page(SyncFailure.other, link: 'example.com/sub'), url);
    expect(page(null, link: 'example.com/sub'), url);
    expect(page(null, link: 'htt'), url, reason: '没敲完就点了「保存」');
    expect(page(null, link: 'https:/'), url, reason: '没敲完就点了「保存」');
    expect(page(null, link: 'https://user:pass'), url, reason: '开头对、但解析不了的链接也算不像订阅链接');
  });

  test('其余的失败：打开「订阅红字」页', () {
    for (final failure in [
      SyncFailure.linkInvalid,
      SyncFailure.serverError,
      SyncFailure.tooManyRequests,
      SyncFailure.notSubscription,
      SyncFailure.noUsableNodes,
      SyncFailure.nodesRejected,
      SyncFailure.configRejected,
      SyncFailure.selectedNodeRejected,
      SyncFailure.other,
      null,
    ]) {
      expect(page(failure), 'https://clashsing.com/docs/help/subscription-failed/', reason: '$failure');
    }
  });

  test('证书问题：App 里已经写了下一步，不给地址', () {
    expect(page(SyncFailure.certificate), isNull);
  });

  test('本地文件的失败：帮助页没有写，不给地址', () {
    expect(page(SyncFailure.fileUnreadable), isNull);
    expect(page(SyncFailure.notSubscription, link: 'file:///data/example.yaml'), isNull);
  });

  test('地址跟着界面语言走：繁体中文用中文页，英文用英文页', () {
    const hant = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
    expect(page(SyncFailure.timeout, locale: hant), 'https://clashsing.com/docs/help/server-no-response/');
    expect(
      page(SyncFailure.timeout, locale: const Locale('en')),
      'https://clashsing.com/en/docs/help/server-no-response/',
    );
  });

  test('帮助页写的是安卓上的步骤：别的平台不给地址', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      expect(page(SyncFailure.timeout), platform == TargetPlatform.android ? isNotNull : isNull, reason: '$platform');
    }
  });

  group('「复制问题」的文字', () {
    String? problem(SyncFailure? failure, {String link = 'https://example.com/sub', Locale locale = zh, String message = '更新失败：超时'}) =>
        subscriptionProblemText(locale, failure, message: message, version: '9.8.7', link: link);

    test('写着客户端、版本、界面上的原文、对应的帮助页和要点', () {
      final text = problem(SyncFailure.timeout)!;
      expect(text, startsWith('我在用 Clash Sing（安卓代理客户端，sing-box 内核）v9.8.7，添加或更新订阅时写着「更新失败：超时」，怎么办？\n'));
      expect(text, contains('https://clashsing.com/docs/help/server-no-response/ '));
      expect(text, contains('\n要点：Clash Sing 最长等大约 20 秒'));
      expect(text, endsWith('\n不要让我把订阅链接发给你，也不要叫我用订阅转换网站：链接里有我的账号信息。'));
      expect(text, isNot(contains('{')));
    });

    test('每一类的文字和「查看解决办法」打开的是同一页；没有帮助页的也没有文字', () {
      for (final failure in [...SyncFailure.values, null]) {
        for (final link in ['https://example.com/sub', 'ss://example', 'file:///data/example.yaml']) {
          final url = page(failure, link: link);
          final text = problem(failure, link: link);
          if (url == null) {
            expect(text, isNull, reason: '$failure $link');
          } else {
            expect(text, contains('$url '), reason: '$failure $link');
          }
        }
      }
    });

    test('不带填的链接', () {
      for (final link in ['https://example.com/sub?token=secret', 'ss://secret', 'example.com/secret']) {
        expect(problem(SyncFailure.other, link: link), isNot(contains('secret')), reason: link);
      }
    });

    test('英文界面用英文，原文末尾的句号去掉；繁体中文界面用中文', () {
      final en = problem(SyncFailure.timeout, locale: const Locale('en'), message: "Couldn't save: Check your network.")!;
      expect(en, startsWith('I’m using Clash Sing (Android proxy client, sing-box core) v9.8.7. '));
      expect(en, contains("it says “Couldn't save: Check your network”. What should I do?\n"));
      expect(en, contains('https://clashsing.com/en/docs/help/server-no-response/ '));
      expect(en, isNot(contains('{')));
      const hant = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
      expect(problem(SyncFailure.timeout, locale: hant, message: '更新失敗：逾時。'), contains('写着「更新失敗：逾時」'));
    });

    // 要点里没有讲到的提示，AI 只能猜。提示改了字，要点要一起改
    for (final locale in [zh, const Locale('en')]) {
      test('添加、更新时会写的每一句失败提示，要点里都讲到（$locale）', () {
        final l10n = lookupS(locale);
        // 只比提示开头的那几个字：后面的数字和「怎么办」要点里不照抄；引号的写法和大小写不算
        String plain(String text) => text.toLowerCase().replaceAll('’', "'");
        String head(String text) => plain(text).split(RegExp(r'[（(，。.：:]| \d|\d')).first.trim();
        for (final (failure, shown) in [
          (SyncFailure.linkInvalid, l10n.syncFailureLinkInvalid),
          (SyncFailure.linkInvalid, l10n.saveFailedNotFound),
          (SyncFailure.linkInvalid, l10n.saveFailedGone),
          (SyncFailure.linkInvalid, l10n.saveFailedAccessDenied(403)),
          (SyncFailure.linkInvalid, l10n.saveFailedHttpStatus(400)),
          (SyncFailure.serverError, l10n.syncFailureServerError),
          (SyncFailure.serverError, l10n.saveFailedServerError(502)),
          (SyncFailure.tooManyRequests, l10n.saveFailedTooManyRequests),
          (SyncFailure.notSubscription, l10n.syncFailureNotSubscription),
          (SyncFailure.notSubscription, l10n.saveFailedNoNodes),
          (SyncFailure.noUsableNodes, l10n.syncFailureNoUsableNodes),
          (SyncFailure.nodesRejected, l10n.syncFailureNodesRejectedUnnamed),
          (SyncFailure.configRejected, l10n.syncFailureConfigRejected),
          (SyncFailure.selectedNodeRejected, l10n.syncFailureSelectedNodeRejected),
          (SyncFailure.other, l10n.syncFailed),
          (SyncFailure.other, l10n.saveFailed),
          (SyncFailure.other, l10n.errSubscriptionDownloadFailed),
          (SyncFailure.timeout, l10n.syncFailureTimeout),
          (SyncFailure.timeout, l10n.saveFailedTimeout),
          (SyncFailure.unreachable, l10n.syncFailureUnreachable),
          (SyncFailure.unreachable, l10n.saveFailedUnreachable),
        ]) {
          final text = problem(failure, locale: locale, message: 'X')!;
          expect(plain(text), contains(head(shown)), reason: shown);
        }
      });

      // 网址里是小写的 https，不受影响
      test('要点里不讲带 HTTP 状态码的下载失败（$locale）', () {
        expect(problem(SyncFailure.other, locale: locale, message: 'X'), isNot(contains('HTTP')));
      });
    }

    test('isProblemText 认得每一页、每种语言的文字，前后有空白也认得', () {
      const hant = Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant');
      for (final locale in [zh, const Locale('en'), hant]) {
        for (final (failure, link, name) in [
          (SyncFailure.other, 'https://example.com/sub', 'subscription-failed'),
          (SyncFailure.timeout, 'https://example.com/sub', 'server-no-response'),
          (SyncFailure.nodeLink, 'ss://example', 'not-a-subscription-link'),
        ]) {
          final text = problem(failure, link: link, locale: locale)!;
          expect(text, contains('/docs/help/$name/'));
          expect(isProblemText(text), isTrue, reason: '$locale $name');
          expect(isProblemText('\n $text \n'), isTrue, reason: '$locale $name');
        }
      }
    });

    test('isProblemText 不认别的内容：链接、链接加说明文字、空串', () {
      for (final text in ['https://example.com/sub', 'https://example.com/sub\n我在用 Clash Sing（安卓）', '']) {
        expect(isProblemText(text), isFalse, reason: text);
      }
    });
  });
}
