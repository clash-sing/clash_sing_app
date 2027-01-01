import 'dart:convert';

import 'package:clash_sing_app/generated/app_localizations_en.dart';
import 'package:clash_sing_app/generated/app_localizations_zh.dart';
import 'package:clash_sing_app/src/common/notification_labels.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 安卓通知栏的文字跟着界面语言：App 写给后台服务的那一份。
void main() {
  setUp(CsSettingsStorage.mockInit);
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  Map<String, dynamic>? written() {
    final raw = CsSettingsStorage.storage.getString('notification_labels');
    return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
  }

  test('安卓：写成当前语言，换语言以后跟着换', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    syncNotificationLabels(SZh());
    expect(written(), {
      'stop': '断开',
      'nextNode': '下一个节点',
      'chooseNode': '选节点',
      'switchedTo': '已换到 {node}',
      'starting': '连接中',
      'started': '已连接',
      'channel': '连接状态',
      'direct': '直连，不经过节点',
      'hiddenInNodeName': ['🇹🇼'],
      'notNodeWords': contains('剩余流量'),
      'lostTitle': 'VPN 已断开',
      'lostText': '重新连接时出错，现在没有走代理。点这里打开 App。',
      'lostChannel': '意外断开提醒',
    });
    syncNotificationLabels(SEn());
    expect(written(), containsPair('stop', 'Disconnect'));
    expect(written(), containsPair('switchedTo', 'Switched to {node}'));
    expect(written(), containsPair('lostTitle', 'VPN disconnected'));
  });

  test('别的平台不写', () {
    for (final platform in TargetPlatform.values.where((p) => p != TargetPlatform.android)) {
      debugDefaultTargetPlatformOverride = platform;
      syncNotificationLabels(SZh());
      expect(written(), isNull, reason: '$platform');
    }
  });
}
