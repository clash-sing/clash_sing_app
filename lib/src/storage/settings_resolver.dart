import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

import 'settings_storage.dart';

/// 按订阅个性化设置的回退解析(顶层函数):profile 定制值优先,
/// 未定制(null)回退全局设置。UI 展示与消费点(下载/测速/合并)共用,
/// 保证两侧读到同一口径的有效值。
///
/// 详见 docs/superpowers/specs/2026-11-08-sqlite-per-subscription-settings-design.md 4.4。

/// 解析订阅下载请求实际使用的 User-Agent。
///
/// profile 与全局均未设置时返回 null,由 HTTP 客户端使用其默认 UA
/// (与既有消费点 `userAgent: SettingsStorage().userAgent` 的可空语义一致)。
String? resolveUserAgent(ProfileEntry p) => p.userAgent ?? SettingsStorage().userAgent;

/// 解析订阅节点测速 URL:profile 定制值 → 全局设置 → 插件内置默认。
String resolveTestUrl(ProfileEntry p) =>
    p.testUrl ?? SettingsStorage().testUrl ?? FlutterSingBoxConstants.defaultTestUrl;

/// 解析订阅下载是否允许不安全连接:profile 定制值(null = 跟随全局)→ 全局设置。
bool resolveAllowInsecure(ProfileEntry p) =>
    p.allowInsecure ?? SettingsStorage().allowInsecureConnections;
