import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/src/data/api/ip_api.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('查到的出口地址不写进系统日志', () async {
    final printed = <String?>[];
    final old = debugPrint;
    debugPrint = (message, {wrapWidth}) => printed.add(message);
    addTearDown(() => debugPrint = old);
    final dio = Dio()
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) => handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: <String, dynamic>{'ip': '203.0.113.7', 'country_code': 'US', 'city': 'Test'},
            ),
          ),
        ),
      );
    expect((await IpApi(dio: dio).getIpInfo()).ip, '203.0.113.7');
    expect(printed.where((line) => line!.contains('203.0.113.7')), isEmpty);
  });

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

  test('走给定的代理：查询站点看到的是代理的出口；每次查询重新取，不用上一次的', () async {
    // 本机的假代理：记下请求要去的地方，一律回 502
    final targets = <String>[];
    final proxy = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(proxy.close);
    proxy.listen((socket) {
      socket.listen((bytes) {
        targets.add(String.fromCharCodes(bytes).split('\r\n').first);
        socket.write('HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n');
        unawaited(socket.close());
      }, onError: (_) {});
    });
    var asked = 0;
    final api = IpApi(
      route: () {
        asked++;
        return 'PROXY 127.0.0.1:${proxy.port}';
      },
    );

    await expectLater(api.getIpInfo(), throwsA(isA<DioException>()));
    expect(targets, [
      'CONNECT api.ip.sb:443 HTTP/1.1',
      'CONNECT ipinfo.io:443 HTTP/1.1',
      'CONNECT ipapi.co:443 HTTP/1.1',
    ]);
    expect(asked, 3);
  });

  group('出口查询走哪里', () {
    setUp(CsSettingsStorage.mockInit);

    test('「系统代理」模式连着：走本机的代理端口，不然查到的是本机自己的 IP', () {
      CsSettingsStorage()
        ..proxyMode = ProxyMode.systemProxy
        ..mixedPort = 8890;
      expect(exitIpRoute(connected: true), 'PROXY 127.0.0.1:8890');
      // 首选端口被占用时用实际生效的端口
      CsSettingsStorage().effectiveMixedPort = 8891;
      expect(exitIpRoute(connected: true), 'PROXY 127.0.0.1:8891');
    });

    test('没连接、或「Tun」模式：直接发', () {
      CsSettingsStorage()
        ..proxyMode = ProxyMode.systemProxy
        ..effectiveMixedPort = 8891;
      expect(exitIpRoute(connected: false), 'DIRECT');
      CsSettingsStorage().proxyMode = ProxyMode.tun;
      expect(exitIpRoute(connected: true), 'DIRECT');
    });
  });
}
