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

/// 在按订阅 resolve 的下载策略内执行一次下载,返回其结果。
///
/// 进入时把证书校验开关写为该订阅的有效值([profile] 为 null 的新订阅
/// 路径取全局默认值),[download] 结束后(finally,无论成败)恢复为全局
/// 设置——per-profile 宽松证书的作用域收敛到该次下载请求本身
/// (spec §7.1「单请求覆盖」),不残留到更新检查等非订阅请求。
/// UA 不是客户端级状态(逐请求传参、天然单请求),调用方直接用
/// [resolveUserAgent](新订阅路径用全局值)取值传入 download。
///
/// [ProfileService.fetchAndParse] 等调用为 await 串行、单 isolate 无并发
/// 窗口,「写入→恢复」的窗口内不会被其他下载交错。
Future<T> withDownloadPolicy<T>({
  ProfileEntry? profile,
  required Future<T> Function() download,
}) async {
  DioClient().allowBadCertificates = profile == null
      ? SettingsStorage().allowInsecureConnections
      : resolveAllowInsecure(profile);
  try {
    return await download();
  } finally {
    DioClient().allowBadCertificates =
        SettingsStorage().allowInsecureConnections;
  }
}
