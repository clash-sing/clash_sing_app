import 'dart:io';

import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// translateSubscriptionError：订阅下载失败给出可读提示，不透出 Dio/底层的英文原文。
/// 测试里没有挂 navigatorKey，走固定中文文案的兜底分支。
void main() {
  // 被测函数经全局 navigatorKey 取 context，需要已初始化的 binding
  TestWidgetsFlutterBinding.ensureInitialized();

  final options = RequestOptions(path: 'https://example.com/sub');

  /// 所有分支的共同底线：不把开发者原文（含「调大 RequestOptions 超时」）甩给用户
  void expectReadable(String message) {
    expect(message, isNot(contains('DioException')));
    expect(message, isNot(contains('RequestOptions')));
    expect(message, isNot(contains('The request')));
    expect(message, isNot(contains('status code')));
  }

  test('连接超时提示检查网络', () {
    final message = translateSubscriptionError(
      DioException.connectionTimeout(
        timeout: const Duration(seconds: 5),
        requestOptions: options,
      ),
    );

    expect(message, contains('连接订阅服务器超时'));
    expectReadable(message);
  });

  test('接收超时提示服务器无响应，与连接超时分开', () {
    final message = translateSubscriptionError(
      DioException.receiveTimeout(
        timeout: const Duration(seconds: 20),
        requestOptions: options,
      ),
    );

    expect(message, contains('没有响应'));
    expectReadable(message);
  });

  test('HTTP 状态码错误显示状态码，而非 Dio 英文长文', () {
    final message = translateSubscriptionError(
      DioException.badResponse(
        statusCode: 404,
        requestOptions: options,
        response: Response<dynamic>(requestOptions: options, statusCode: 404),
      ),
    );

    expect(message, contains('404'));
    expectReadable(message);
  });

  test('连接层失败提示无法连接', () {
    final message = translateSubscriptionError(
      DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: const SocketException('Connection refused'),
      ),
    );

    expect(message, contains('无法连接订阅服务器'));
    expectReadable(message);
  });

  test('下载到一半连接断了，和连不上同一句：条目里写的也是「连不上服务器」', () {
    final message = translateSubscriptionError(
      DioException(
        requestOptions: options,
        type: DioExceptionType.unknown,
        error: const HttpException('Connection closed while receiving data'),
      ),
    );

    expect(message, contains('无法连接订阅服务器'));
    expectReadable(message);
  });

  test('证书校验失败保留针对性提示', () {
    final message = translateSubscriptionError(
      DioException(
        requestOptions: options,
        type: DioExceptionType.unknown,
        error: const HandshakeException(
          'CERTIFICATE_VERIFY_FAILED: unable to get local issuer certificate',
        ),
      ),
    );

    expect(message, contains('证书校验失败'));
    expectReadable(message);
  });

  test('未知 Dio 错误不透出英文原文', () {
    final message = translateSubscriptionError(
      DioException(requestOptions: options, type: DioExceptionType.unknown),
    );

    expect(message, contains('订阅下载失败'));
    expectReadable(message);
  });

  test('非 Dio 异常不透出原始英文', () {
    final message = translateSubscriptionError(Exception('boom'));

    expect(message, contains('订阅下载失败'));
    expect(message, isNot(contains('boom')));
  });
}
