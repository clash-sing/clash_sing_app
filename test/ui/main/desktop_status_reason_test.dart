import 'dart:ui';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/src/ui/main/destop/desktop_status.dart';
import 'package:clash_sing_app/src/utils/vpn_error_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// 没连上的原因：最常见的几类内核报错先写一句看得懂的话，下面照旧写内核的原文（排查要用它）。
void main() {
  final zh = lookupS(const Locale('zh'));

  String? reason(String detail) => DesktopStatus.reasonText(zh, VpnErrorKind.other, detail);

  test('端口被占用（Windows）：先说端口被占用、怎么办，下面是原文', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const raw = 'start inbound: start inbound/mixed[mixed]: listen tcp 127.0.0.1:7890: bind: address already in use';
    final r = reason(raw)!;
    expect(r.split('\n').first, zh.connectFailPortInUse);
    expect(r.split('\n').last, raw);
  });

  test('Windows 上的端口被占用（系统的说法不同）：同一句', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const raw =
        'start inbound: start inbound/mixed[mixed]: listen tcp 127.0.0.1:7890: bind: Only one usage of each socket address (protocol/network address/port) is normally permitted.';
    expect(reason(raw)!.split('\n').first, zh.connectFailPortInUse);
  });

  test('Windows 以外（例如 macOS）端口被占用：只叫人关掉占用它的程序，不提只有 Windows 才有的「系统代理端口」设置', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    const raw = 'start inbound: start inbound/mixed[mixed]: listen tcp 127.0.0.1:7890: bind: address already in use';
    final hant = lookupS(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'));
    for (final l10n in [zh, lookupS(const Locale('en')), hant]) {
      final r = DesktopStatus.reasonText(l10n, VpnErrorKind.other, raw)!;
      expect(r.split('\n').first, l10n.connectFailPortInUseCloseApp);
      expect(r.split('\n').last, raw);
    }
    expect(zh.connectFailPortInUseCloseApp, isNot(contains('系统代理端口')));
    expect(lookupS(const Locale('en')).connectFailPortInUseCloseApp, isNot(contains('System Proxy Port')));
  });

  test('订阅的配置内核读不了（整份读不了、某个节点设置有误）：说是订阅配置的问题', () {
    for (final raw in [
      'decode config: outbounds[4].transport: unknown transport type: xhttp',
      'initialize outbound[5]: bad port range: 443,20000:30000',
    ]) {
      final r = reason(raw)!;
      expect(r.split('\n').first, zh.connectFailBadConfig, reason: raw);
      expect(r.split('\n').last, raw);
    }
  });

  test('规则集下载失败：说明句写下一步（检查网络后重试），下面接原文；拿不到原文时只写说明句', () {
    const raw = 'initial rule-set: geosite-cn: Get "https://example.com/geosite-cn.srs": dial tcp: i/o timeout';
    final hant = lookupS(const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant'));
    final en = lookupS(const Locale('en'));
    for (final l10n in [zh, en, hant]) {
      final r = DesktopStatus.reasonText(l10n, VpnErrorKind.ruleSetDownload, raw)!;
      expect(r.split('\n').first, l10n.connectFailRuleSetHint);
      expect(r.split('\n').last, raw);
      expect(DesktopStatus.reasonText(l10n, VpnErrorKind.ruleSetDownload, null), l10n.connectFailRuleSetHint);
      expect(DesktopStatus.reasonText(l10n, VpnErrorKind.ruleSetDownload, ''), l10n.connectFailRuleSetHint);
    }
    expect(zh.connectFailRuleSetHint, '首次连接要下载分流规则，没有下载下来：检查网络后重试。');
    expect(en.connectFailRuleSetHint, 'The first connection downloads routing rules, and the download failed. Check your network, then retry.');
    expect(hant.connectFailRuleSetHint, '首次連線要下載分流規則，沒有下載下來：檢查網路後重試。');
  });

  test('认不出的：照旧只写原文', () {
    expect(reason('dial tcp: i/o timeout'), 'dial tcp: i/o timeout');
    expect(reason(''), isNull);
  });
}
