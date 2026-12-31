import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:clash_sing_app/src/utils/app_logger.dart';
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:dio/dio.dart';

/// 将订阅下载抛出的异常翻译为用户可读的提示。
///
/// 覆盖「添加订阅」「更新订阅」与 TV Web 导入三条路径：任何分支都不直接把
/// Dio / 底层库的英文原文（如 `DioException [unknown]: null`、「请调大
/// RequestOptions 超时」）展示给用户；需要细节的原始异常一律写入日志。
String translateSubscriptionError(Object error) {
  // navigatorKey 挂在 GoRouter 上，App 运行期一般可用；冷启动极早期为 null
  // 时退化为固定中文文案，避免空串。
  final context = navigatorKey.currentContext;
  String localized(String Function(S s) select, String fallback) =>
      context != null ? select(S.of(context)) : fallback;

  if (error is DioException) {
    // 超时：Dio 的原文是给开发者看的英文长句，换成可读提示。
    // 连接/发送超时是本机网络或服务器不可达；接收超时是已建连但服务器
    // 迟迟不返回数据——分开提示，用户才能分清是哪一侧的问题。
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
        return localized((s) => s.errSubscriptionTimeout, '连接订阅服务器超时，请检查网络后重试');
      case DioExceptionType.receiveTimeout:
        return localized(
          (s) => s.errSubscriptionReceiveTimeout,
          '订阅服务器长时间没有响应，请稍后重试',
        );
      case DioExceptionType.badCertificate:
        final host = error.requestOptions.uri.host;
        return localized(
          (s) => s.errCertVerifyFailed(host),
          '$host: 证书校验失败,站点证书链可能不完整或不受信任',
        );
      case DioExceptionType.connectionError:
        // 连接层失败（DNS 解析失败 / 拒绝连接 / 断网等），inner 多为
        // SocketException 或 HttpException。
        return localized(
          (s) => s.errSubscriptionNetworkUnreachable,
          '无法连接订阅服务器，请检查网络或订阅地址',
        );
      case DioExceptionType.badResponse:
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
      case DioExceptionType.transformTimeout:
        break;
    }

    final inner = error.error;

    // TLS 握手失败。典型场景:订阅站点证书链不完整(未下发中间证书),
    // 且本机没有中间证书缓存(如全新系统/虚拟机),导致无法构建到
    // 可信根的完整链 —— 即 CERTIFICATE_VERIFY_FAILED。
    if (inner is HandshakeException) {
      final detail = '${inner.message} ${inner.osError?.message ?? ''}';
      if (detail.contains('CERTIFICATE_VERIFY_FAILED')) {
        final host = error.requestOptions.uri.host;
        return localized(
          (s) => s.errCertVerifyFailed(host),
          '$host: 证书校验失败,站点证书链可能不完整或不受信任',
        );
      }
      // 其余握手失败同样不透出英文原文，统一走下方兜底
    }
    if (isConnectionLost(inner)) {
      return localized(
        (s) => s.errSubscriptionNetworkUnreachable,
        '无法连接订阅服务器，请检查网络或订阅地址',
      );
    }

    // 兜底：不展示 Dio 的英文原文；有 HTTP 状态码时给出状态码，便于用户
    // 判断链接是否失效（如机场订阅过期返回 404/403）。原文写入日志。
    AppLogger.w('订阅下载失败', tag: 'SubscriptionNetwork', error: error);
    final statusCode = error.response?.statusCode;
    if (statusCode != null) {
      return localized(
        (s) => s.errSubscriptionHttpStatus(statusCode),
        '订阅下载失败（HTTP $statusCode），请检查订阅链接是否有效',
      );
    }
    return localized((s) => s.errSubscriptionDownloadFailed, '订阅下载失败，请稍后重试');
  }

  // 非 Dio 异常：多为解析/本地文件错误，同样不透出原始英文
  AppLogger.w('订阅下载失败（非 Dio 异常）', tag: 'SubscriptionNetwork', error: error);
  return localized((s) => s.errSubscriptionDownloadFailed, '订阅下载失败，请稍后重试');
}
