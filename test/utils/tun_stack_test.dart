import 'dart:async';
import 'dart:convert';

import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:clash_sing_app/src/utils/tun_stack.dart';
import 'package:flutter_test/flutter_test.dart';

/// Android 17（SDK 37）的本地网络保护会拦住 sing-box 在隧道地址上的 TCP 转发
/// （system / mixed 协议栈在 172.19.0.1 上开监听，对端 172.19.0.2 落在隧道网卡自己的网段）。
/// 目标版本 37 的包没有 ACCESS_LOCAL_NETWORK 权限时：连接显示成功、UDP 通、TCP 握手全部超时。
/// gvisor 协议栈不开系统套接字，不受影响。
void main() {
  group('tunStackFor：该用哪个隧道协议栈', () {
    test('Android 17 及以上用 gvisor', () {
      expect(tunStackFor(isAndroid: true, sdkInt: 37), 'gvisor');
      expect(tunStackFor(isAndroid: true, sdkInt: 38), 'gvisor');
    });

    test('Android 16 及以下不指定（内核按默认选）', () {
      expect(tunStackFor(isAndroid: true, sdkInt: 36), isNull);
      expect(tunStackFor(isAndroid: true, sdkInt: 26), isNull);
    });

    test('Android 上取不到系统版本：按最保险的来，用 gvisor（各版本都能用）', () {
      expect(tunStackFor(isAndroid: true, sdkInt: null), 'gvisor');
    });

    test('别的平台不指定', () {
      expect(tunStackFor(isAndroid: false, sdkInt: null), isNull);
      expect(tunStackFor(isAndroid: false, sdkInt: 37), isNull);
    });
  });

  group('resolveTunStack：读系统版本', () {
    setUp(debugResetTunStackCache);
    tearDown(debugResetTunStackCache);

    test('不是 Android：不读系统版本，不指定', () async {
      var reads = 0;
      final stack = await resolveTunStack(isAndroid: false, readSdkInt: () async { reads++; return 37; });
      expect(stack, isNull);
      expect(reads, 0);
    });

    test('读到的系统版本只读一次，之后复用', () async {
      var reads = 0;
      Future<int> read() async { reads++; return 37; }
      expect(await resolveTunStack(isAndroid: true, readSdkInt: read), 'gvisor');
      expect(await resolveTunStack(isAndroid: true, readSdkInt: read), 'gvisor');
      expect(reads, 1);
    });

    test('Android 16：不指定', () async {
      expect(await resolveTunStack(isAndroid: true, readSdkInt: () async => 36), isNull);
    });

    test('读失败：这一次按 gvisor，不记住，下一次重新读', () async {
      var reads = 0;
      Future<int> read() async { reads++; if (reads == 1) throw StateError('boom'); return 36; }
      expect(await resolveTunStack(isAndroid: true, readSdkInt: read), 'gvisor');
      expect(await resolveTunStack(isAndroid: true, readSdkInt: read), isNull);
      expect(reads, 2);
    });
  });

  group('resolveTunStack：两次调用重叠', () {
    setUp(debugResetTunStackCache);
    tearDown(debugResetTunStackCache);

    test('第一次还没读完时又来一次：共用同一次读取', () async {
      var reads = 0;
      final gate = Completer<int>();
      Future<int> read() { reads++; return gate.future; }
      final a = resolveTunStack(isAndroid: true, readSdkInt: read);
      final b = resolveTunStack(isAndroid: true, readSdkInt: read);
      gate.complete(36);
      expect(await a, isNull);
      expect(await b, isNull);
      expect(reads, 1);
    });

    test('共用的那次读取失败：两边都按 gvisor，之后重新读', () async {
      var reads = 0;
      final gate = Completer<int>();
      Future<int> read() { reads++; return gate.future; }
      final a = resolveTunStack(isAndroid: true, readSdkInt: read);
      final b = resolveTunStack(isAndroid: true, readSdkInt: read);
      gate.completeError(StateError('boom'));
      expect(await a, 'gvisor');
      expect(await b, 'gvisor');
      expect(reads, 1);
      expect(await resolveTunStack(isAndroid: true, readSdkInt: () async { reads++; return 36; }), isNull);
      expect(reads, 2);
    });
  });

  group('resolveTunStack：失败分支的边角', () {
    setUp(debugResetTunStackCache);
    tearDown(debugResetTunStackCache);

    test('旧的读取失败时已经有新的读取在进行：不清掉新的', () async {
      var reads = 0;
      final oldGate = Completer<int>();
      final newGate = Completer<int>();
      final oldCall = resolveTunStack(isAndroid: true, readSdkInt: () { reads++; return oldGate.future; });
      debugResetTunStackCache();
      final newCall = resolveTunStack(isAndroid: true, readSdkInt: () { reads++; return newGate.future; });
      oldGate.completeError(StateError('boom'));
      expect(await oldCall, 'gvisor');
      // 新的读取还在：再来的调用共用它，不重新读
      final third = resolveTunStack(isAndroid: true, readSdkInt: () { reads++; return Future.value(37); });
      newGate.complete(36);
      expect(await newCall, isNull);
      expect(await third, isNull);
      expect(reads, 2);
    });

    test('读取函数在返回 Future 之前就抛错：同样按 gvisor，下一次重新读', () async {
      var reads = 0;
      Future<int> read() { reads++; if (reads == 1) throw StateError('boom'); return Future.value(36); }
      expect(await resolveTunStack(isAndroid: true, readSdkInt: read), 'gvisor');
      expect(await resolveTunStack(isAndroid: true, readSdkInt: read), isNull);
      expect(await resolveTunStack(isAndroid: true, readSdkInt: read), isNull);
      expect(reads, 2);
    });
  });

  group('applyTunStack：写进配置', () {
    Map<String, dynamic> config() => {
      'inbounds': [
        {'type': 'tun', 'tag': 'tun', 'auto_route': true},
        {'type': 'mixed', 'tag': 'mixed', 'listen_port': 8890},
      ],
    };

    test('只给 tun 入站加 stack，别的入站和别的字段不动', () {
      final c = config();
      applyTunStack(c, 'gvisor');
      expect(c['inbounds'][0], {'type': 'tun', 'tag': 'tun', 'auto_route': true, 'stack': 'gvisor'});
      expect(c['inbounds'][1], {'type': 'mixed', 'tag': 'mixed', 'listen_port': 8890});
    });

    test('不指定时配置原样', () {
      final c = config();
      applyTunStack(c, null);
      expect(c, config());
    });

    test('入站自带别的 stack 时换成指定的', () {
      for (final own in ['system', 'mixed', '']) {
        final c = config();
        (c['inbounds'][0] as Map)['stack'] = own;
        applyTunStack(c, 'gvisor');
        expect(c['inbounds'][0]['stack'], 'gvisor', reason: 'stack: "$own"');
      }
    });

    test('不指定时保留入站自带的 stack', () {
      final c = config();
      (c['inbounds'][0] as Map)['stack'] = 'system';
      applyTunStack(c, null);
      expect(c['inbounds'][0]['stack'], 'system');
    });

    test('接真实模型的输出：SingBox.fromJson(...).toJson() 里的 tun 入站是 Map，写得进去', () {
      final singBox = SingBox.fromJson({
        'dns': <String, dynamic>{},
        'route': <String, dynamic>{},
        'outbounds': <dynamic>[],
        'inbounds': [
          {'type': 'tun', 'tag': 'tun', 'address': ['172.19.0.1/30'], 'auto_route': true, 'strict_route': true},
          {'type': 'mixed', 'tag': 'mixed', 'listen': '127.0.0.1', 'listen_port': 8890},
        ],
      });
      final config = singBox.toJson();
      applyTunStack(config, 'gvisor');
      final out = jsonDecode(jsonEncode(config)) as Map<String, dynamic>;
      final tun = (out['inbounds'] as List).firstWhere((i) => i['type'] == 'tun') as Map;
      expect(tun['stack'], 'gvisor');
      expect(tun['auto_route'], isTrue);
      final mixed = (out['inbounds'] as List).firstWhere((i) => i['type'] == 'mixed') as Map;
      expect(mixed.containsKey('stack'), isFalse);
    });

    test('没有 inbounds 或形状不对：不抛错', () {
      expect(() => applyTunStack(<String, dynamic>{}, 'gvisor'), returnsNormally);
      expect(() => applyTunStack({'inbounds': 'x'}, 'gvisor'), returnsNormally);
    });
  });
}
