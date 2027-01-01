import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/theme/app_tone.dart';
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
    // 这一页开在手机浏览器里，按钮也用品牌蓝
    final brand = AppTone.brand.toARGB32().toRadixString(16).substring(2).toUpperCase();
    expect(body, contains('button{background:#$brand;'));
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

    test('Wi-Fi、有线网卡优先于排在前面、名字认不出的网卡上的私有地址', () async {
      // 名字认不出的网卡排在前面，地址又是私有网段：按顺序取第一个可用地址会拿到它
      for (final lan in ['wlan0', 'eth0', 'en0']) {
        expect(
          await hostWith([
            _nic('foo0', ['10.0.0.7']),
            _nic(lan, ['192.168.1.23']),
          ]),
          '192.168.1.23',
          reason: lan,
        );
      }
    });

    test('名字认不出时，私有网段的地址优先于排在前面的非私有地址', () async {
      expect(
        await hostWith([
          _nic('foo0', ['100.64.12.5']),
          _nic('bar0', ['172.16.0.7']),
        ]),
        '172.16.0.7',
      );
    });

    test('名字认不出、又没有私有网段地址时，退回第一个可用地址（例如运营商级 NAT 的 100.64/10）', () async {
      expect(
        await hostWith([
          _nic('tun0', ['172.19.0.1']),
          _nic('mlan0', ['100.64.12.5']),
        ]),
        '100.64.12.5',
      );
    });

    test('跳过 464XLAT 的网卡和地址（Android 10 起网卡名是 v4-<网卡>，地址在 192.0.0.0/29）', () async {
      expect(
        await hostWith([
          _nic('v4-wlan0', ['192.0.0.4']),
          _nic('mlan0', ['100.64.12.5']),
        ]),
        '100.64.12.5',
      );
      expect(
        await hostWith([
          _nic('foo0', ['192.0.0.4']),
          _nic('bar0', ['100.64.12.5']),
        ]),
        '100.64.12.5',
      );
    });

    // 下面四条每条只靠一条排除规则：地址都不在别的规则的范围里，也没有可以优先选的别的网卡
    test('只有 464XLAT 网卡（v4-<网卡> 或 clat）、地址是普通私有地址时，取不到地址', () async {
      expect(await hostWith([_nic('v4-wlan0', ['10.0.0.1'])]), isNull);
      expect(await hostWith([_nic('clat4', ['10.0.0.1'])]), isNull);
    });

    test('名字认不出的网卡只有链路本地地址（169.254/16）时，取不到地址', () async {
      expect(await hostWith([_nic('foo0', ['169.254.10.2'])]), isNull);
    });

    test('名字认不出的网卡只有 192.0.0.0/29 地址时，取不到地址', () async {
      expect(await hostWith([_nic('foo0', ['192.0.0.4'])]), isNull);
    });

    test('名字认不出的网卡只有回环地址时，取不到地址', () async {
      expect(await hostWith([_nic('foo0', ['127.0.0.1'])]), isNull);
    });

    test('同一层有多个候选时取排在前面的那个', () async {
      // 名字认不出、都是私有网段
      expect(
        await hostWith([
          _nic('foo0', ['10.0.0.7']),
          _nic('bar0', ['172.16.0.7']),
        ]),
        '10.0.0.7',
      );
      // 名字认不出、都不是私有网段
      expect(
        await hostWith([
          _nic('foo0', ['100.64.12.5']),
          _nic('bar0', ['100.64.12.6']),
        ]),
        '100.64.12.5',
      );
      // 名字认得出（有线、Wi-Fi 各一张）：取排在前面的那张，不按网卡类型排先后
      expect(
        await hostWith([
          _nic('eth0', ['192.168.1.8']),
          _nic('wlan0', ['192.168.1.23']),
        ]),
        '192.168.1.8',
      );
      expect(
        await hostWith([
          _nic('wlan0', ['192.168.1.23']),
          _nic('eth0', ['192.168.1.8']),
        ]),
        '192.168.1.23',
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
      // 进入网卡查询时发信号：stop 一定落在网卡查询期间，不靠固定延时去猜
      final entered = Completer<void>();
      final svc = WebImportService.forTest(
        listInterfaces: () {
          entered.complete();
          return gate.future;
        },
      );
      addTearDown(svc.stop);
      final pending = svc.start(onSubmit: (_, _) {});
      await entered.future;
      await svc.stop();
      gate.complete([_nic('wlan0', ['192.168.1.23'])]);
      expect(await pending, isNull);
      expect(svc.isRunning, isFalse);
    });

    test('前一次启动晚于后一次完成：前一次作废，提交只交给后一次的回调', () async {
      final firstGate = Completer<List<LanInterface>>();
      // 第一次进入网卡查询时发信号：第二次 start 一定落在第一次的网卡查询期间
      final firstEntered = Completer<void>();
      var calls = 0;
      final svc = WebImportService.forTest(
        listInterfaces: () {
          calls++;
          if (calls == 1) {
            firstEntered.complete();
            return firstGate.future;
          }
          return Future.value([_nic('wlan0', ['192.168.1.23'])]);
        },
      );
      addTearDown(svc.stop);
      var firstSubmits = 0;
      Uri? secondGot;
      final first = svc.start(onSubmit: (_, _) => firstSubmits++);
      await firstEntered.future;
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

  group('不等待地紧接着 stop 或 start', () {
    Future<List<LanInterface>> wlan() async => [_nic('wlan0', ['192.168.1.23'])];

    /// 向本机回环上的导入服务提交一个订阅链接（服务监听所有地址，假网卡的地址只用于展示）
    Future<int> post(HttpClient client, int port) async {
      final req = await client.postUrl(Uri(scheme: 'http', host: '127.0.0.1', port: port, path: '/import'));
      req.headers.contentType = ContentType('application', 'x-www-form-urlencoded');
      req.write('url=https%3A%2F%2Fexample.com%2Fsub');
      final resp = await req.close();
      await resp.drain<void>();
      return resp.statusCode;
    }

    test('start 之后立即 stop：start 返回 null，服务不再监听', () async {
      final svc = WebImportService.forTest(listInterfaces: wlan);
      addTearDown(svc.stop);
      final pending = svc.start(onSubmit: (_, _) {});
      await svc.stop();
      expect(await pending, isNull, reason: 'stop 之前发起的 start 仍然启动了服务');
      expect(svc.isRunning, isFalse);
    });

    test('前一个服务还在关闭时连续两次 start：只有后一次生效，提交只交给后一次的回调', () async {
      final svc = WebImportService.forTest(listInterfaces: wlan);
      addTearDown(svc.stop);
      expect(await svc.start(onSubmit: (_, _) {}), isNotNull);

      var firstSubmits = 0;
      Uri? secondGot;
      final first = svc.start(onSubmit: (_, _) => firstSubmits++);
      final second = svc.start(onSubmit: (link, _) => secondGot = link);
      expect(await first, isNull, reason: '先发起的 start 覆盖了后发起的 start');
      final url = await second;
      expect(url, isNotNull);
      expect(svc.isRunning, isTrue);

      final client = HttpClient();
      addTearDown(client.close);
      expect(await post(client, url!.port), 200);
      expect(secondGot.toString(), 'https://example.com/sub');
      expect(firstSubmits, 0);
    });

    test('端口绑定期间 stop：start 返回 null，绑定好的端口关掉', () async {
      final svc = WebImportService.forTest(listInterfaces: wlan);
      addTearDown(svc.stop);
      // 先在回环上绑一个真实端口，等 stop 之后再交给服务：stop 一定落在绑定期间
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = socket.port;
      final bindEntered = Completer<void>();
      final bindGate = Completer<void>();
      final pending = IOOverrides.runZoned(
        () => svc.start(onSubmit: (_, _) {}),
        serverSocketBind: (address, bindPort, {backlog = 0, v6Only = false, shared = false}) async {
          bindEntered.complete();
          await bindGate.future;
          return socket;
        },
      );
      await bindEntered.future;
      await svc.stop();
      bindGate.complete();
      expect(await pending, isNull);
      expect(svc.isRunning, isFalse);
      final client = HttpClient();
      addTearDown(client.close);
      await expectLater(post(client, port), throwsA(isA<SocketException>()));
    });
  });

  test('列网卡时出错：start 返回 null，不抛异常，不留监听', () async {
    final svc = WebImportService.forTest(listInterfaces: () async => throw const SocketException('boom'));
    addTearDown(svc.stop);
    expect(await svc.start(onSubmit: (_, _) {}), isNull);
    expect(svc.isRunning, isFalse);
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
