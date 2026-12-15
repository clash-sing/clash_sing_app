import 'package:clash_sing_app/src/data/api/ip_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('首个源返回不可解析内容时回退到下一个源', () async {
    final requested = <String>[];
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requested.add(options.uri.toString());
          if (options.uri.host == 'api.ip.sb') {
            // 模拟被劫持 / 人机挑战页：HTTP 200 但内容不是 JSON。
            // 不能因为一个源的坏响应就放弃后续备用源。
            handler.resolve(
              Response<String>(
                requestOptions: options,
                statusCode: 200,
                data: '<html>challenge</html>',
              ),
            );
            return;
          }
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: <String, dynamic>{
                'ip': '1.2.3.4',
                'country': 'US',
                'city': 'Test',
              },
            ),
          );
        },
      ),
    );

    final model = await IpApi(dio: dio).getIpInfo();

    expect(model.ip, '1.2.3.4');
    expect(requested.length, 2);
  });

  test('所有源都不可解析时抛出最后一个源的真实异常', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) => handler.resolve(
          Response<String>(
            requestOptions: options,
            statusCode: 200,
            data: '<html>blocked</html>',
          ),
        ),
      ),
    );

    // 关键是不能抛 "Null check operator used on a null value"
    await expectLater(
      IpApi(dio: dio).getIpInfo(),
      throwsA(isA<FormatException>()),
    );
  });

  test('每次查询都用新连接：换节点后沿用旧连接，查到的还是上一个节点的出口', () async {
    final persistent = <bool>[];
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          persistent.add(options.persistentConnection);
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: <String, dynamic>{'ip': '192.0.2.1'},
            ),
          );
        },
      ),
    );

    await IpApi(dio: dio).getIpInfo();

    expect(persistent, [false]);
  });
}
