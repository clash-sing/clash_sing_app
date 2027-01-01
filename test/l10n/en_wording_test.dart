import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

/// 英文文案：节点这个概念只用一个词（和侧栏的「Proxies」一样），标题和按钮用句首大写。
void main() {
  final arb = (jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, dynamic>)
    ..removeWhere((key, value) => key.startsWith('@') || value is! String);

  test('节点只叫 proxy / proxies，不叫 node / nodes（占位符的名字不算）', () {
    final mixed = {
      for (final MapEntry(:key, :value) in arb.entries)
        if (RegExp(
          r'\bnodes?\b',
          caseSensitive: false,
        ).hasMatch((value as String).replaceAll(RegExp(r'\{[^}]*\}'), '')))
          key: value,
    };
    expect(mixed, isEmpty);
  });

  test('缩写和所有格用弯撇号', () {
    final straight = {
      for (final MapEntry(:key, :value) in arb.entries)
        if (RegExp(r"[A-Za-z]'[A-Za-z]").hasMatch(value as String)) key: value,
    };
    expect(straight, isEmpty);
  });

  test('词的前面不用弯撇号（引号没有配对）', () {
    final open = {
      for (final MapEntry(:key, :value) in arb.entries)
        if (RegExp(r'(^|\s)’').hasMatch(value as String)) key: value,
    };
    expect(open, isEmpty);
  });

  test('到期还剩 1 天写 day，多天写 days', () {
    final l10n = lookupS(const Locale('en'));
    expect([l10n.daysUnit(1), l10n.daysUnit(2)], ['day', 'days']);
  });

  test('标题和按钮是句首大写（专有名词、缩写除外）', () {
    const expected = {
      'checkUpdate': 'Check for updates',
      'autoCheckUpdateTitle': 'Auto-check for updates',
      'updateAvailableTitle': 'Update available',
      'ruleLabelIpCidr': 'IP address / CIDR',
      'ruleLabelSourceIpCidr': 'Source IP address / CIDR',
      'proxyGroup': 'Proxy group',
      'proxyMode': 'Proxy mode',
      'proxyModeTun': 'Tun mode',
      'proxyModeSystemProxy': 'System proxy',
      'systemProxyPort': 'System proxy port',
      'launchAtLoginTitle': 'Launch at startup',
      'activeSubscription': 'Active subscription',
      'lastUpdated': 'Last updated',
      'expandAll': 'Expand all',
      'collapseAll': 'Collapse all',
      'helperUpdateDialogTitle': 'System service update available',
      'helperUpdateRestartNow': 'Update now',
      'helperUpdateSkip': 'Skip for now',
      'serviceRestoreDialogTitle': 'System service not running',
      'serviceRestoreStartNow': 'Start service',
      'globalSettingsDefaultTestUrl': 'Default test URL',
      'nodesSection': 'Proxies',
      'noProxies': 'No proxies yet',
      'appendRulesGlobalTitle': 'Global rules',
      'appendRulesProfileTitle': 'Subscription rules',
    };
    expect({for (final key in expected.keys) key: arb[key]}, expected);
  });
}
