import 'dart:async';
import 'dart:io';

import 'package:clash_sing_app/src/tv/web_import_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// start 返回 null 有几种原因：绑定端口连续失败、取不到局域网地址、启动中被
/// stop 或新的 start 取代。页面只在「取不到局域网地址」时写这句原因，
/// noLanAddress 只在这一种情况下为真，每次 start 开始时复位。
void main() {
  test('取不到局域网地址：start 返回 null，noLanAddress 为真', () async {
    final svc = WebImportService.forTest(listInterfaces: () async => [_nic('tun0', ['172.19.0.1'])]);
    addTearDown(svc.stop);
    expect(await svc.start(onSubmit: (_, _) {}), isNull);
    expect(svc.noLanAddress, isTrue);
  });

  test('下一次 start 开始时复位：这次取到了地址，noLanAddress 为假', () async {
    var nics = <LanInterface>[];
    final svc = WebImportService.forTest(listInterfaces: () async => nics);
    addTearDown(svc.stop);
    expect(await svc.start(onSubmit: (_, _) {}), isNull);
    expect(svc.noLanAddress, isTrue);
    nics = [_nic('wlan0', ['192.168.1.23'])];
    expect(await svc.start(onSubmit: (_, _) {}), isNotNull);
    expect(svc.noLanAddress, isFalse);
  });

  test('绑定端口连续失败：start 返回 null，noLanAddress 为假', () async {
    final svc = WebImportService.forTest(listInterfaces: () async => [_nic('wlan0', ['192.168.1.23'])]);
    addTearDown(svc.stop);
    var binds = 0;
    final url = await IOOverrides.runZoned(
      () => svc.start(onSubmit: (_, _) {}),
      serverSocketBind: (address, port, {backlog = 0, v6Only = false, shared = false}) {
        binds++;
        return Future.error(const SocketException('bind failed'));
      },
    );
    expect(url, isNull);
    expect(binds, 3);
    expect(svc.noLanAddress, isFalse);
  });

  test('网卡查询期间被 stop 取代：即使查到的列表里没有可用地址，noLanAddress 也为假', () async {
    final gate = Completer<List<LanInterface>>();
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
    gate.complete([]);
    expect(await pending, isNull);
    expect(svc.noLanAddress, isFalse);
  });

  test('绑定端口期间被新的 start 取代：前一次返回 null，noLanAddress 为假', () async {
    final svc = WebImportService.forTest(listInterfaces: () async => [_nic('wlan0', ['192.168.1.23'])]);
    addTearDown(svc.stop);
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final bindEntered = Completer<void>();
    final bindGate = Completer<void>();
    final first = IOOverrides.runZoned(
      () => svc.start(onSubmit: (_, _) {}),
      serverSocketBind: (address, port, {backlog = 0, v6Only = false, shared = false}) async {
        bindEntered.complete();
        await bindGate.future;
        return socket;
      },
    );
    await bindEntered.future;
    final second = svc.start(onSubmit: (_, _) {});
    bindGate.complete();
    expect(await first, isNull);
    expect(await second, isNotNull);
    expect(svc.noLanAddress, isFalse);
  });
}

LanInterface _nic(String name, List<String> addrs) =>
    (name: name, addresses: [for (final a in addrs) InternetAddress(a)]);
