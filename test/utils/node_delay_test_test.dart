import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/utils/node_delay_test.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

ClientGroupItem _item(String tag, [String type = 'shadowsocks']) =>
    ClientGroupItem(tag: tag, type: type, urlTestTime: 0, urlTestDelay: 0);

ClientGroup _group(String tag, List<ClientGroupItem> items, {String type = 'selector'}) => ClientGroup(
  tag: tag,
  type: type,
  selectable: true,
  selected: items.isEmpty ? '' : items.first.tag,
  isExpand: false,
  items: items,
);

/// 相当于环境变量 http_proxy 指向一个连不上的代理。
class _EnvironmentProxy extends HttpOverrides {
  @override
  String findProxyFromEnvironment(Uri url, Map<String, String>? environment) => 'PROXY 127.0.0.1:1';
}

void main() {
  group('leafNodes', () {
    test('展开嵌套分组，只留节点，去重并保持顺序', () {
      final groups = [
        _group('proxy', [_item('auto', 'urltest'), _item('node-a'), _item('node-b'), _item('direct', 'direct')]),
        _group('auto', [_item('node-b'), _item('node-c')], type: 'urltest'),
      ];
      expect(leafNodes('proxy', groups), ['node-a', 'node-b', 'direct', 'node-c']);
    });

    test('分组互相引用时不死循环', () {
      final groups = [
        _group('g1', [_item('g2', 'selector'), _item('node-a')]),
        _group('g2', [_item('g1', 'selector'), _item('node-b')]),
      ];
      expect(leafNodes('g1', groups), ['node-a', 'node-b']);
    });

    test('找不到这个分组时为空', () {
      expect(leafNodes('missing', [_group('proxy', [_item('node-a')])]), isEmpty);
    });
  });

  group('testNodes', () {
    test('每个节点一出结果就回报，同时最多测 concurrency 个', () async {
      var running = 0, peak = 0;
      final gates = <String, Completer<NodeDelay>>{};
      final reported = <String, NodeDelay>{};
      Future<NodeDelay> probe(String tag) async {
        running++;
        peak = running > peak ? running : peak;
        final c = gates[tag] = Completer<NodeDelay>();
        final r = await c.future;
        running--;
        return r;
      }

      final done = testNodes(
        ['a', 'b', 'c'],
        probe,
        concurrency: 2,
        onResult: (tag, r) => reported[tag] = r,
      );
      await pumpEventQueue();
      expect(gates.keys, ['a', 'b']);
      gates['b']!.complete(const NodeDelayFailed());
      await pumpEventQueue();
      // b 失败马上回报，不等 a
      expect(reported.keys, ['b']);
      expect(gates.keys, ['a', 'b', 'c']);
      gates['a']!.complete(const NodeDelayOk(120));
      gates['c']!.complete(const NodeDelayOk(80));
      expect(await done, isTrue);
      expect(peak, 2);
      expect(reported['a'], const NodeDelayOk(120));
      expect(reported['b'], const NodeDelayFailed());
    });

    test('测不成（接口连不上）时不再发起新的，返回 false，也不回报', () async {
      final asked = <String>[];
      final reported = <String>[];
      final ok = await testNodes(
        ['a', 'b', 'c'],
        (tag) async {
          asked.add(tag);
          return const NodeDelayUnknown();
        },
        concurrency: 1,
        onResult: (tag, _) => reported.add(tag),
      );
      expect(ok, isFalse);
      expect(asked, ['a']);
      expect(reported, isEmpty);
    });
  });

  group('clashApiDelayProbe', () {
    late HttpServer server;
    final requests = <Uri>[];
    Future<void> Function(HttpRequest r) respond = (r) async {};

    setUp(() async {
      requests.clear();
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((r) async {
        requests.add(r.uri);
        await respond(r);
        await r.response.close();
      });
    });
    tearDown(() => server.close(force: true));

    NodeDelayProbe probe() => clashApiDelayProbe(
      port: server.port,
      url: 'https://example.com/204',
      timeout: const Duration(seconds: 5),
    );

    test('200 带延迟：成功；节点名和参数按 URL 编码', () async {
      respond = (r) async {
        r.response.headers.contentType = ContentType.json;
        r.response.write(jsonEncode({'delay': 123}));
      };
      expect(await probe()('香港 01/备用'), const NodeDelayOk(123));
      final uri = requests.single;
      expect(uri.pathSegments, ['proxies', '香港 01/备用', 'delay']);
      expect(uri.queryParameters, {'timeout': '5000', 'url': 'https://example.com/204'});
    });

    test('503（内核测了没通过）与 504（超时）：失败', () async {
      respond = (r) async {
        r.response.statusCode = 503;
      };
      expect(await probe()('node-a'), const NodeDelayFailed());
      respond = (r) async {
        r.response.statusCode = 504;
      };
      expect(await probe()('node-a'), const NodeDelayFailed());
    });

    test('404（内核里没有这个节点）、回应看不懂：测不成', () async {
      respond = (r) async {
        r.response.statusCode = 404;
      };
      expect(await probe()('node-a'), const NodeDelayUnknown());
      respond = (r) async {
        r.response.write('not json');
      };
      expect(await probe()('node-a'), const NodeDelayUnknown());
    });

    test('内核收了请求、到点也不回答：只算这个节点不通', () async {
      final hang = Completer<void>();
      addTearDown(hang.complete);
      respond = (r) => hang.future;
      final p = clashApiDelayProbe(
        port: server.port,
        url: '',
        timeout: const Duration(milliseconds: 50),
        grace: const Duration(milliseconds: 50),
      );
      expect(await p('node-a'), const NodeDelayFailed());
    });

    test('接口连不上：测不成', () async {
      final port = server.port;
      await server.close(force: true);
      final p = clashApiDelayProbe(port: port, url: '', timeout: const Duration(seconds: 5));
      expect(await p('node-a'), const NodeDelayUnknown());
    });

    // http://：内核这个接口会换成它自己的默认地址。没有协议头、没有主机名：内核对每个节点都回 503
    for (final url in [
      'http://example.com/204',
      'example.com/204',
      'example.com:443/204',
      'https://',
      'https:///204',
      'https://[',
      'https://example .com/204',
      // Dart 会替它改正、内核不认的写法
      r'https://example.com\204',
      r'https:\\example.com/204',
      'https://example.com/%ZZ',
      'https://example.com/100%',
      'https://a b@example.com/204',
      'https://example.com%20/204',
      'https://example.com/\x01',
    ]) {
      test('测试地址不是完整的 https:// 地址（$url）：不发请求，测不成', () async {
        respond = (r) async {
          r.response.statusCode = 503;
        };
        expect(await clashApiDelayProbe(port: server.port, url: url)('node-a'), const NodeDelayUnknown());
        expect(requests, isEmpty);
      });
    }

    // 端口 0 和大于 65535 的：内核对每个节点都回 503
    for (final port in [0, 65536, 99999]) {
      test('测试地址的端口不在 1～65535（$port）：不发请求，测不成', () async {
        respond = (r) async {
          r.response.statusCode = 503;
        };
        final result = await clashApiDelayProbe(port: server.port, url: 'https://example.com:$port/204')('node-a');
        expect(result, const NodeDelayUnknown(), reason: '端口 $port 不能用，却把节点判成了不通');
        expect(requests, isEmpty, reason: '端口 $port 不能用，却发了请求');
      });
    }

    for (final url in [
      'https://example.com/204',
      'https://example.com:1/204',
      'https://example.com:443/204',
      'https://example.com:8443/204',
      'https://example.com:65535/204',
    ]) {
      test('测试地址的端口能用（$url）：照常逐个测速', () async {
        respond = (r) async {
          r.response.write(jsonEncode({'delay': 1}));
        };
        expect(await clashApiDelayProbe(port: server.port, url: url)('node-a'), const NodeDelayOk(1));
        expect(requests.single.queryParameters['url'], url);
      });
    }

    for (final url in ['https://example.com', 'https://example.com/', 'https://example.com:8443/a%20b?c=d&e=1']) {
      test('完整的 https:// 地址（$url）：照常测，原样交给内核', () async {
        respond = (r) async {
          r.response.write(jsonEncode({'delay': 1}));
        };
        expect(await clashApiDelayProbe(port: server.port, url: url)('node-a'), const NodeDelayOk(1));
        expect(requests.single.queryParameters['url'], url);
      });
    }

    test('环境变量里设了代理：请求照样直连本机，不经代理', () async {
      respond = (r) async {
        r.response.write(jsonEncode({'delay': 1}));
      };
      final result = await HttpOverrides.runWithHttpOverrides(
        () => clashApiDelayProbe(port: server.port, url: '')('node-a'),
        _EnvironmentProxy(),
      );
      expect(result, const NodeDelayOk(1));
      expect(requests, hasLength(1));
    });

    test('默认超时和内核整组测速一样是 15 秒', () async {
      respond = (r) async {
        r.response.write(jsonEncode({'delay': 1}));
      };
      await clashApiDelayProbe(port: server.port, url: '')('node-a');
      expect(requests.single.queryParameters['timeout'], '15000');
    });

    test('url 为空时不带 url 参数（内核用自己的默认测试地址）', () async {
      respond = (r) async {
        r.response.write(jsonEncode({'delay': 1}));
      };
      await clashApiDelayProbe(port: server.port, url: '', timeout: const Duration(seconds: 5))('node-a');
      expect(requests.single.queryParameters, {'timeout': '5000'});
    });
  });
}
