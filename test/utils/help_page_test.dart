import 'dart:ui';

import 'package:clash_sing_app/src/utils/help_page.dart';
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
  });

  test('其余的失败：打开「订阅红字」页', () {
    for (final failure in [
      SyncFailure.linkInvalid,
      SyncFailure.serverError,
      SyncFailure.notSubscription,
      SyncFailure.noUsableNodes,
      SyncFailure.nodesRejected,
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
}
