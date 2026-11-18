import 'dart:io';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:clash_sing_app/main.dart';
import 'package:dio/dio.dart';

/// 将订阅下载抛出的异常翻译为用户可读的提示。
///
/// 覆盖「添加订阅」与「更新订阅」两条路径,替代直接展示
/// `DioException [unknown]: null` 这类黑盒报错。
String translateSubscriptionError(Object error) {
  if (error is DioException) {
    // 超时：Dio 的原文是给开发者看的英文长句，换成可读提示
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      final context = navigatorKey.currentContext;
      return context != null
          ? S.of(context).errSubscriptionTimeout
          : '连接订阅服务器超时，请检查网络后重试';
    }
    final inner = error.error;

    // TLS 握手失败。典型场景:订阅站点证书链不完整(未下发中间证书),
    // 且本机没有中间证书缓存(如全新系统/虚拟机),导致无法构建到
    // 可信根的完整链 —— 即 CERTIFICATE_VERIFY_FAILED。
    if (inner is HandshakeException) {
      final detail = '${inner.message} ${inner.osError?.message ?? ''}';
      final host = error.requestOptions.uri.host;
      if (detail.contains('CERTIFICATE_VERIFY_FAILED')) {
        final context = navigatorKey.currentContext;
        // navigatorKey 挂在 GoRouter 上,App 运行期一般可用;
        // 冷启动极早期为 null 时退化为固定文案,避免空串。
        return context != null
            ? S.of(context).errCertVerifyFailed(host)
            : '$host: 证书校验失败,站点证书链可能不完整或不受信任';
      }
      return inner.message;
    }
    if (inner is ArgumentError) {
      return inner.message.toString();
    }
    if (inner is HttpException) {
      return inner.message.toString();
    }
    if (inner is SocketException) {
      return inner.message.toString();
    }
  }
  return error.toString();
}
