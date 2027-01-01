import 'dart:ui';

import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart'
    show hasSubscriptionScheme, looksLikeSubscriptionLink;
import 'package:clash_sing_app/src/utils/problem_text.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/foundation.dart';

/// 添加、更新订阅失败时，官网上讲怎么解决的那一页的地址；没有对应的页时是 null。
///
/// - 帮助页写的是安卓上的步骤：别的平台是 null。
/// - 本地文件的失败（读不了、内容不对）帮助页没有写：是 null。
/// - 证书问题：是 null，失败的地方有一颗键直接去那一项。没有那颗键的地方（电视导入页）把
///   [certificatePage] 设成 true，打开的页里有这一类。
/// - [link] 是填的链接。它不像订阅链接时，不管报的是哪一类失败，原因都在链接本身。
String? subscriptionHelpUrl(Locale locale, SyncFailure? failure, {String link = '', bool certificatePage = false}) {
  final page = _subscriptionHelpPage(failure, link: link, certificatePage: certificatePage);
  return page == null ? null : _helpUrl(locale, page);
}

/// 「复制问题」复制的文字，讲的和 [subscriptionHelpUrl] 打开的是同一页；没有对应的页时是 null。
///
/// [message] 是界面上写的失败说明，只能是 App 自己写好的句子：不带节点名、链接，也不带系统或网络库
/// 返回的原文，这段文字会被贴到别处去。
String? subscriptionProblemText(
  Locale locale,
  SyncFailure? failure, {
  required String message,
  required String version,
  String link = '',
}) {
  final page = _subscriptionHelpPage(failure, link: link);
  if (page == null) return null;
  return problemText(locale, page: page, url: _helpUrl(locale, page), message: message, version: version);
}

/// 页名（`docs/help/` 后面那一段）是和官网约定的，两边要一起改。
String? _subscriptionHelpPage(SyncFailure? failure, {required String link, bool certificatePage = false}) {
  if (defaultTargetPlatform != TargetPlatform.android) return null;
  if (failure == SyncFailure.certificate && !certificatePage) return null;
  if (failure == SyncFailure.fileUnreadable || isLocalFileSubscription(link.trim())) return null;
  return failure == SyncFailure.nodeLink ||
          // 没给链接的（电视导入页）按失败的类别走
          (link.trim().isNotEmpty && !hasSubscriptionScheme(link)) ||
          !looksLikeSubscriptionLink(link) ||
          Uri.tryParse(link.trim()) == null
      ? 'not-a-subscription-link'
      : switch (failure) {
          SyncFailure.timeout || SyncFailure.unreachable => 'server-no-response',
          _ => 'subscription-failed',
        };
}

/// 官网上使用帮助的首页。
String helpHomeUrl(Locale locale) => _helpUrl(locale, null);

String _helpUrl(Locale locale, String? page) {
  // 官网只有中文和英文；繁体中文的界面用中文页
  final prefix = locale.languageCode == 'zh' ? '' : 'en/';
  return 'https://clashsing.com/${prefix}docs/help/${page == null ? '' : '$page/'}';
}
