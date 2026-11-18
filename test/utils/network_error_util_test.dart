import 'package:clash_sing_app/src/utils/network_error_util.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// translateSubscriptionError：订阅下载超时给出可读提示，不透出 Dio 的英文原文。
/// 测试里没有挂 navigatorKey，走固定文案的兜底分支。
void main() {
  // 被测函数经全局 navigatorKey 取 context，需要已初始化的 binding
  TestWidgetsFlutterBinding.ensureInitialized();

  final options = RequestOptions(path: 'https://example.com/sub');

  for (final type in [
    DioExceptionType.connectionTimeout,
    DioExceptionType.sendTimeout,
    DioExceptionType.receiveTimeout,
  ]) {
    test('$type 翻译为超时提示', () {
      final message = translateSubscriptionError(
        DioException(requestOptions: options, type: type),
      );

      expect(message, contains('超时'));
      expect(message, isNot(contains('DioException')));
      expect(message, isNot(contains('The request')));
    });
  }

  test('非超时的 Dio 错误保持原有行为', () {
    final error = DioException(requestOptions: options, type: DioExceptionType.badResponse);

    expect(translateSubscriptionError(error), error.toString());
  });
}
