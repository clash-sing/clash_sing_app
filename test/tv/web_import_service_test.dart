import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/tv/web_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late WebImportService service;
  setUp(() async {
    service = WebImportService.forTest();
  });
  tearDown(() async {
    await service.stop();
  });

  test('start 返回可访问的导入 URL，GET 返回表单页', () async {
    final url = await service.start(onSubmit: (_, _) {});
    expect(url, isNotNull);
    final client = HttpClient();
    addTearDown(client.close);
    final resp = await client.getUrl(url!).then((r) => r.close());
    expect(resp.statusCode, 200);
    final body = await resp.transform(utf8.decoder).join();
    expect(body, contains('<form'));
  });

  test('POST 有效 url 触发 onSubmit 且回 200', () async {
    Uri? gotLink; String? gotName;
    final url = await service.start(onSubmit: (link, name) { gotLink = link; gotName = name; });
    final client = HttpClient();
    addTearDown(client.close);
    final req = await client.postUrl(url!.resolve('/import'));
    req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
    const form = 'url=https%3A%2F%2Fexample.com%2Fsub&name=%E6%B5%8B%E8%AF%95';
    req.write(form);
    final resp = await req.close();
    expect(resp.statusCode, 200);
    await resp.transform(utf8.decoder).join();
    // onSubmit 在响应完成后同步触发
    expect(gotLink.toString(), 'https://example.com/sub');
    expect(gotName, '测试');
  });

  test('POST 空 url 回 400 且不触发 onSubmit', () async {
    var called = false;
    final url = await service.start(onSubmit: (_, _) => called = true);
    final client = HttpClient();
    addTearDown(client.close);
    final req = await client.postUrl(url!.resolve('/import'));
    req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
    req.write('url=');
    final resp = await req.close();
    expect(resp.statusCode, 400);
    expect(called, isFalse);
  });

  test('stop 后 isRunning 为 false 且端口不可再访问', () async {
    final url = await service.start(onSubmit: (_, _) {});
    await service.stop();
    expect(service.isRunning, isFalse);
    final client = HttpClient();
    addTearDown(client.close);
    expect(
      () => client.getUrl(url!).then((r) => r.close()),
      throwsA(anything),
    );
  });

  group('选局域网地址', () {
    Future<String?> hostWith(List<LanInterface> nics) async {
      final svc = WebImportService.forTest(listInterfaces: () async => nics);
      addTearDown(svc.stop);
      final url = await svc.start(onSubmit: (_, _) {});
      return url?.host;
    }

    test('VPN 连着时跳过隧道网卡，取 Wi-Fi 的地址', () async {
      // 隧道网卡排在前面：只取第一个非回环地址会拿到隧道地址，手机打不开
      expect(
        await hostWith([
          _nic('tun0', ['172.19.0.1']),
          _nic('wlan0', ['192.168.1.23']),
        ]),
        '192.168.1.23',
      );
    });

    test('有线网卡同样优先于其它虚拟网卡', () async {
      expect(
        await hostWith([
          _nic('clat4', ['192.0.0.4']),
          _nic('dummy0', ['10.20.0.1']),
          _nic('eth0', ['192.168.3.8']),
        ]),
        '192.168.3.8',
      );
    });

    test('名字认不出时取私有网段的地址，跳过链路本地地址', () async {
      expect(
        await hostWith([
          _nic('foo0', ['169.254.10.2']),
          _nic('bar0', ['10.0.0.7']),
        ]),
        '10.0.0.7',
      );
    });

    test('只有隧道网卡时取不到地址，start 返回 null 且不留服务', () async {
      final svc = WebImportService.forTest(
        listInterfaces: () async => [_nic('tun0', ['172.19.0.1'])],
      );
      addTearDown(svc.stop);
      expect(await svc.start(onSubmit: (_, _) {}), isNull);
      expect(svc.isRunning, isFalse);
    });
  });

  group('启动过程中被停止或被新的启动取代', () {
    test('启动还没完成时 stop：start 返回 null，服务不再监听', () async {
      final gate = Completer<List<LanInterface>>();
      final svc = WebImportService.forTest(listInterfaces: () => gate.future);
      addTearDown(svc.stop);
      final pending = svc.start(onSubmit: (_, _) {});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await svc.stop();
      gate.complete([_nic('wlan0', ['192.168.1.23'])]);
      expect(await pending, isNull);
      expect(svc.isRunning, isFalse);
    });

    test('前一次启动晚于后一次完成：前一次作废，提交只交给后一次的回调', () async {
      final firstGate = Completer<List<LanInterface>>();
      var calls = 0;
      final svc = WebImportService.forTest(
        listInterfaces: () {
          calls++;
          return calls == 1 ? firstGate.future : Future.value([_nic('wlan0', ['192.168.1.23'])]);
        },
      );
      addTearDown(svc.stop);
      var firstSubmits = 0;
      Uri? secondGot;
      final first = svc.start(onSubmit: (_, _) => firstSubmits++);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final second = await svc.start(onSubmit: (link, _) => secondGot = link);
      expect(second, isNotNull);
      firstGate.complete([_nic('wlan0', ['192.168.1.23'])]);
      expect(await first, isNull);
      expect(svc.isRunning, isTrue);

      // 服务监听所有地址，假网卡的地址只用于展示；请求走本机回环
      final local = Uri(scheme: 'http', host: '127.0.0.1', port: second!.port);
      final client = HttpClient();
      addTearDown(client.close);
      final req = await client.postUrl(local.resolve('/import'));
      req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
      req.write('url=https%3A%2F%2Fexample.com%2Fsub');
      final resp = await req.close();
      await resp.drain<void>();
      expect(resp.statusCode, 200);
      expect(secondGot.toString(), 'https://example.com/sub');
      expect(firstSubmits, 0);

      // 停止之后，后一次的服务也关掉，没有遗留的监听
      await svc.stop();
      expect(svc.isRunning, isFalse);
      expect(() => client.getUrl(local).then((r) => r.close()), throwsA(anything));
    });
  });

  test('POST file:// 地址回 400，不触发 onSubmit', () async {
    var called = false;
    final url = await service.start(onSubmit: (_, _) => called = true);
    final client = HttpClient();
    addTearDown(client.close);
    final req = await client.postUrl(url!.resolve('/import'));
    req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
    req.write('url=file%3A%2F%2F%2Fdata%2Flocal%2Ftmp%2Fa.yaml');
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    expect(resp.statusCode, 400);
    expect(called, isFalse);
    expect(body, isNot(contains('file://')));
  });

  test('提交成功后，手机上的提示让用户去电视上看结果，不说要在电视上确认', () async {
    final url = await service.start(onSubmit: (_, _) {});
    final client = HttpClient();
    addTearDown(client.close);
    final req = await client.postUrl(url!.resolve('/import'));
    req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
    req.write('url=https%3A%2F%2Fexample.com%2Fsub');
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    expect(resp.statusCode, 200);
    expect(body, isNot(contains('确认')));
    expect(body, contains('电视'));
  });
}

/// 测试用网卡：只给名字和 IPv4 地址
LanInterface _nic(String name, List<String> addrs) =>
    (name: name, addresses: [for (final a in addrs) InternetAddress(a)]);
