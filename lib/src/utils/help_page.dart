import 'dart:ui';

import 'package:clash_sing_app/src/blocs/subscription/add_subscription_cubit.dart' show looksLikeSubscriptionLink;
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/foundation.dart';

/// 添加、更新订阅失败时，官网上讲怎么解决的那一页的地址；没有对应的页时是 null。
///
/// - 帮助页写的是安卓上的步骤：别的平台是 null。
/// - 本地文件的失败（读不了、内容不对）帮助页没有写：是 null。
/// - 证书问题：是 null，失败的地方有一颗键直接去那一项。没有那颗键的地方（电视导入页）把
///   [certificatePage] 设成 true，打开的页里有这一类。
/// - [link] 是填的链接。它不像订阅链接时，不管报的是哪一类失败，原因都在链接本身。
///
/// 页名（`docs/help/` 后面那一段）是和官网约定的，两边要一起改。
String? subscriptionHelpUrl(Locale locale, SyncFailure? failure, {String link = '', bool certificatePage = false}) {
  if (defaultTargetPlatform != TargetPlatform.android) return null;
  if (failure == SyncFailure.certificate && !certificatePage) return null;
  if (failure == SyncFailure.fileUnreadable || isLocalFileSubscription(link.trim())) return null;
  final page = failure == SyncFailure.nodeLink || !looksLikeSubscriptionLink(link)
      ? 'not-a-subscription-link'
      : switch (failure) {
          SyncFailure.timeout || SyncFailure.unreachable => 'server-no-response',
          _ => 'subscription-failed',
        };
  // 官网只有中文和英文；繁体中文的界面用中文页
  final prefix = locale.languageCode == 'zh' ? '' : 'en/';
  return 'https://clashsing.com/${prefix}docs/help/$page/';
}
