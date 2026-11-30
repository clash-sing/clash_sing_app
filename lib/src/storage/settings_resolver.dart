import 'dart:async';

import 'package:clash_sing_app/src/storage/db/db.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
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

/// 证书策略窗口的串行链：`allowBadCertificates` 是客户端级共享状态，
/// 同一时刻只能有一个「写入→下载→恢复」窗口在途。调用方可能并发发起
/// （如「全部更新」对每个订阅不 await 地调 sync），由本链串行化，
/// 后发起者必须等前一个窗口结束后才写入自己的策略。
Future<void> _policyChain = Future<void>.value();

/// 只给测试用：把串行链清空。每条 widget 测试各有一个假时钟，上一条测试没等完的下载
/// 留在链上，换了一条测试以后等不到它；在 `setUp` 里调一次，测试之间就不讲先后顺序。
@visibleForTesting
void resetDownloadPolicyChain() => _policyChain = Future<void>.value();

/// 在按订阅 resolve 的下载策略内执行一次下载,返回其结果。
///
/// 进入时把证书校验开关写为该订阅的有效值([profile] 为 null 的新订阅
/// 路径取全局默认值),[download] 结束后(finally,无论成败)恢复为全局
/// 设置——per-profile 宽松证书的作用域收敛到该次下载请求本身
/// (spec §7.1「单请求覆盖」),不残留到更新检查等非订阅请求。
/// UA 不是客户端级状态(逐请求传参、天然单请求),调用方直接用
/// [resolveUserAgent](新订阅路径用全局值)取值传入 download。
///
/// 策略窗口经 [_policyChain] 串行化,即使调用方并发发起下载
/// (如 `SubsCubit.syncAll` 不 await 地批量同步),各订阅的证书策略
/// 也不会互相覆盖。
Future<T> withDownloadPolicy<T>({
  ProfileEntry? profile,
  // 新订阅（还没有 profile 行）在添加页上选的证书策略；null = 跟随全局
  bool? allowInsecure,
  required Future<T> Function() download,
}) async {
  final previous = _policyChain;
  final releaser = Completer<void>();
  _policyChain = releaser.future;
  await previous;
  try {
    DioClient().allowBadCertificates = profile == null
        ? allowInsecure ?? SettingsStorage().allowInsecureConnections
        : resolveAllowInsecure(profile);
    return await download();
  } finally {
    DioClient().allowBadCertificates =
        SettingsStorage().allowInsecureConnections;
    releaser.complete();
  }
}
