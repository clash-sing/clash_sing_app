import 'package:flutter_sing_box/flutter_sing_box.dart' show ProfileService;
import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:dio/dio.dart';

/// 订阅更新为什么失败，归成几类。
///
/// 界面上写的是类别（「更新失败：超时」），不是抓到的原文：原文多半是英文的
/// `SocketException: Failed host lookup …`，普通用户读不懂，也来不及读。原文进日志。
enum SyncFailure {
  /// 连不上服务器（域名解析不了、连接被拒、没有网络、握手被中断）。
  unreachable,

  /// 超时。
  timeout,

  /// 链接失效：服务器明确拒绝了（4xx）。
  linkInvalid,

  /// 服务器出错（5xx），或者请求太频繁被暂时拒绝（429）。
  serverError,

  /// 证书问题（证书校验没过：证书链不完整、过期、不受信任）。
  certificate,

  /// 拿到了内容，但不是订阅（解析失败）。
  notSubscription,

  /// 文件读不了（本地文件订阅：文件不在了、没有权限）。
  fileUnreadable,

  /// 别的原因。
  other,
}

/// 把抓到的错误归类。
SyncFailure classifySyncFailure(Object error) {
  if (error is DioException) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return SyncFailure.timeout;
      case DioExceptionType.badCertificate:
        return SyncFailure.certificate;
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode ?? 0;
        // 429 是请求太频繁：链接没有失效，是服务器那边暂时不给，过一会儿再试就行
        if (status == 429 || status >= 500) return SyncFailure.serverError;
        if (status >= 400) return SyncFailure.linkInvalid;
        return SyncFailure.other;
      case DioExceptionType.cancel:
        return SyncFailure.other;
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        // 握手失败、域名解析失败等都包在里面：看包着的是什么
        final inner = error.error;
        if (inner == null) {
          return error.type == DioExceptionType.connectionError ? SyncFailure.unreachable : SyncFailure.other;
        }
        final kind = classifySyncFailure(inner);
        // 连接错误里包着认不出的东西：仍然是连不上
        return kind == SyncFailure.other && error.type == DioExceptionType.connectionError
            ? SyncFailure.unreachable
            : kind;
    }
  }
  if (error is TlsException) {
    // 只有「证书校验没过」才是证书问题。握手被中断（域名被干扰、连接被重置）也是
    // HandshakeException，那是连不上：写成「证书问题」，人会去开「允许不安全连接」，没有用
    return isCertificateVerifyFailure(error) ? SyncFailure.certificate : SyncFailure.unreachable;
  }
  if (error is SocketException) return SyncFailure.unreachable;
  // 本地文件订阅：文件不在了、没有权限。插件对不存在的文件抛的是普通的
  // `Exception('File not exists')`，只能认它的文案（插件改了这一句，这里要跟着改）
  if (error is FileSystemException) return SyncFailure.fileUnreadable;
  if (error is Exception && error.toString().contains('File not exists')) return SyncFailure.fileUnreadable;
  if (error is TimeoutException) return SyncFailure.timeout;
  // 内容拿到了但读不懂：JSON / YAML 解析失败
  if (error is FormatException) return SyncFailure.notSubscription;
  if (_isParseFailureFromPlugin(error)) return SyncFailure.notSubscription;
  return SyncFailure.other;
}

/// 是不是「证书校验没过」（证书链不完整、过期、不受信任）。
bool isCertificateVerifyFailure(Object error) {
  if (error is CertificateException) return true;
  if (error is TlsException) {
    return '${error.message} ${error.osError?.message ?? ''}'.contains('CERTIFICATE_VERIFY_FAILED');
  }
  return false;
}

/// 插件（flutter_sing_box 的 `SingBoxConfigProvider.provide`）解析订阅内容失败时抛出的东西。
///
/// 抓取和解析在插件的同一个函数里，App 这边分不出是哪一步失败的；插件又把解析时的各种
/// 错误（包括类型对不上）一律包成普通的 `Exception`。所以只能认它的文案：
/// `Exception: Error: …`（包过的 Error）、`Invalid base64 string`（解析出来一个节点都没有，
/// 机场返回登录页、报错文本、空内容时都是这个）、`Invalid content`。
/// **这依赖插件的文案**：插件改了这几句，这里要跟着改（有测试走真实的解析器守着）。
/// 不用 `TypeError` 判断：它也可能来自更新流程里别处的代码，那时写「内容不是订阅」是错的。
bool _isParseFailureFromPlugin(Object error) {
  if (error is! Exception) return false;
  final text = error.toString();
  return text.startsWith('Exception: Error:') ||
      text.contains('Invalid base64 string') ||
      text.contains('Invalid content');
}

/// 更新失败以后，条目里那一行右边给的下一步。
enum SyncFailureAction {
  /// 再更新一次。
  retry,

  /// 打开这个订阅的编辑页（去改链接）。
  edit,

  /// 打开这个订阅的编辑页，去它自己的「跳过证书校验」那里。
  certificate,
}

/// 这一类失败的下一步是什么。重试有用的才给「重试」：
/// - 连不上、超时、服务器出错、文件读不了、原因不明：多半是一时的，再试一次
///   （本地文件订阅不能改链接，文件放回去以后再试就行）。
/// - 链接失效、内容不是订阅：链接本身不对，重试多少次都一样，去改链接。
/// - 证书校验没过：去这个订阅自己的「跳过证书校验」。不指向设置里的全局开关：全局开关会
///   影响所有订阅，而且订阅自己设成「关」时全局开关不起作用。
///
/// [localFile]：本地文件订阅。它的链接改不了，编辑页帮不上忙；把文件改好以后再读一次就行，
/// 所以这两类也给「重试」。
SyncFailureAction syncFailureActionFor(SyncFailure? failure, {bool localFile = false}) => switch (failure) {
  SyncFailure.linkInvalid || SyncFailure.notSubscription =>
    localFile ? SyncFailureAction.retry : SyncFailureAction.edit,
  SyncFailure.certificate => SyncFailureAction.certificate,
  _ => SyncFailureAction.retry,
};

/// 下一步的叫法。
String syncFailureActionLabel(S l10n, SyncFailureAction action) => switch (action) {
  SyncFailureAction.retry => l10n.retry,
  SyncFailureAction.edit => l10n.syncActionEdit,
  SyncFailureAction.certificate => l10n.syncActionCertificate,
};

/// 类别的叫法。
String syncFailureLabel(S l10n, SyncFailure failure) => switch (failure) {
  SyncFailure.unreachable => l10n.syncFailureUnreachable,
  SyncFailure.timeout => l10n.syncFailureTimeout,
  SyncFailure.linkInvalid => l10n.syncFailureLinkInvalid,
  SyncFailure.serverError => l10n.syncFailureServerError,
  SyncFailure.certificate => l10n.syncFailureCertificate,
  SyncFailure.notSubscription => l10n.syncFailureNotSubscription,
  SyncFailure.fileUnreadable => l10n.syncFailureFileUnreadable,
  SyncFailure.other => l10n.syncFailureOther,
};

/// 「更新失败：超时」。类别不明时只写「更新失败」。
String syncFailedText(S l10n, SyncFailure? failure) => failure == null || failure == SyncFailure.other
    ? l10n.syncFailed
    : l10n.syncFailedBecause(syncFailureLabel(l10n, failure));

/// 保存订阅失败时写在链接输入框下面的那一句：「保存失败：超时」。
///
/// - 证书校验没过：一句完整的话，带上下一步（把下面这个订阅自己的「跳过证书校验」打开）
///   ——这一页上没有别的地方说。
/// - 原因不明：这一页上没有别的线索，带上原文 [detail] 的第一行（最多 80 个字符）；
///   连原文也没有才只写「保存失败」。订阅条目的更新失败不这样做（见 [syncFailedText]）。
String saveFailedText(S l10n, SyncFailure? failure, {String? detail}) {
  if (failure == SyncFailure.certificate) return l10n.saveFailedCertificate;
  if (failure != null && failure != SyncFailure.other) {
    return l10n.saveFailedBecause(syncFailureLabel(l10n, failure));
  }
  final line = firstLineOf(detail);
  return line.isEmpty ? l10n.saveFailed : l10n.saveFailedBecause(line);
}

/// 原文的第一行，去掉两头的空白；超过 [max] 个字符时截断并加「…」。
String firstLineOf(String? text, {int max = 80}) {
  final line = (text ?? '').trim().split('\n').first.trim();
  return line.length <= max ? line : '${line.substring(0, max)}…';
}

/// 订阅的链接是不是本地文件。和编辑页用同一个解析（`file:` 地址、Windows 盘符路径都算）；
/// 解析不了的按「不是」。
bool isLocalFileSubscription(String url) {
  try {
    return ProfileService.parseSubscribeLink(url).isScheme('file');
  } catch (_) {
    return false;
  }
}
