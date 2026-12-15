import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_sing_box/flutter_sing_box.dart';

/// 逐个节点测速。
///
/// 内核的整组测速（`urlTest`）只把测通的节点写进测速记录，测不通的节点记录被删掉，
/// 和没测过一样，界面只能等最坏情况的时间过去再判「超时」（见 `LatencyVerdicts`）。
/// 内核的 Clash API 有单个节点的测速接口 `GET /proxies/{节点}/delay`：测通返回延迟，
/// 测不通马上返回 503，超时返回 504；测通的结果同样写进内核的测速记录（和整组测速
/// 是同一份），所以界面上的延迟数字照常更新。这里逐个调用它，测不通的马上就知道。

/// 一个节点的测速结果。
sealed class NodeDelay {
  const NodeDelay();
}

/// 测通了，[ms] 是延迟（毫秒）。
final class NodeDelayOk extends NodeDelay {
  const NodeDelayOk(this.ms);
  final int ms;

  @override
  bool operator ==(Object other) => other is NodeDelayOk && other.ms == ms;

  @override
  int get hashCode => ms.hashCode;
}

/// 内核测了，没测通（连不上、超时）。
final class NodeDelayFailed extends NodeDelay {
  const NodeDelayFailed();

  @override
  bool operator ==(Object other) => other is NodeDelayFailed;

  @override
  int get hashCode => 1;
}

/// 没测成：接口连不上、内核里没有这个节点、回应看不懂。不说明节点通不通。
final class NodeDelayUnknown extends NodeDelay {
  const NodeDelayUnknown();

  @override
  bool operator ==(Object other) => other is NodeDelayUnknown;

  @override
  int get hashCode => 2;
}

/// 测一个节点。
typedef NodeDelayProbe = Future<NodeDelay> Function(String tag);

/// [groupTag] 这一组里要测的节点：成员是分组的，展开成它的成员（和内核整组测速一样，
/// 嵌套分组里的节点也测）。这一组自己的节点排在前面，嵌套分组的按层往后排；去重；
/// 找不到这一组时为空。
List<String> leafNodes(String groupTag, List<ClientGroup> groups) {
  final byTag = {for (final g in groups) g.tag: g};
  if (!byTag.containsKey(groupTag)) return const [];
  final queue = [groupTag];
  final seenGroups = {groupTag};
  final nodes = <String>{};
  for (var i = 0; i < queue.length; i++) {
    for (final item in byTag[queue[i]]!.items ?? const <ClientGroupItem>[]) {
      if (!byTag.containsKey(item.tag)) {
        nodes.add(item.tag);
      } else if (seenGroups.add(item.tag)) {
        queue.add(item.tag);
      }
    }
  }
  return nodes.toList();
}

/// 逐个测 [tags]，同时最多 [concurrency] 个（内核整组测速也是一批 10 个），每测完一个就
/// 调用 [onResult]。有一个没测成（[NodeDelayUnknown]）就不再发起新的，等已发起的结束后
/// 返回 false，由调用方退回内核的整组测速；全部测成返回 true。
Future<bool> testNodes(
  List<String> tags,
  NodeDelayProbe probe, {
  int concurrency = 10,
  void Function(String tag, NodeDelay result)? onResult,
}) async {
  var next = 0;
  var failed = false;
  Future<void> worker() async {
    while (!failed && next < tags.length) {
      final tag = tags[next++];
      final result = await probe(tag);
      if (result is NodeDelayUnknown) {
        failed = true;
        return;
      }
      onResult?.call(tag, result);
    }
  }

  await Future.wait([for (var i = 0; i < concurrency && i < tags.length; i++) worker()]);
  return !failed;
}

/// 经本机的 Clash API（`127.0.0.1:[port]`）测一个节点。[url] 是测试地址，空字符串时
/// 不传，内核用它自己的默认地址。
///
/// [url] 不是完整的 `https://` 地址时测不成（[NodeDelayUnknown]），由调用方退回整组测速：
/// 内核的这个接口会丢掉 `http://` 地址、改用默认地址，测出来的不是设置的那个地址；没有协议头
/// 或主机名、有写错的字符、端口不在 1～65535 的地址，内核对每个节点都回 503，和节点不通分不开。
///
/// [timeout] 是交给内核的超时，默认和内核整组测速一样（`C.TCPTimeout`，15 秒）：超时的节点会
/// 被内核删掉测速记录，比整组测速短的话，弱网下慢但能用的节点会被判成不通。
///
/// 内核到点会回 504。有的节点类型拨号时不理会超时（例如 SSH），内核到点也不回答：再多等
/// [grace]，仍没有回答就算这一个节点不通。
NodeDelayProbe clashApiDelayProbe({
  required int port,
  required String url,
  Duration timeout = const Duration(seconds: 15),
  Duration grace = const Duration(seconds: 3),
}) {
  if (url.isNotEmpty) {
    // Uri 会替写错的地址改正（反斜杠、没写对的 % 转义、空格），内核不会。改正过的和原文不一样，
    // 凭这个认出来，不逐种列举。写明的默认端口 Uri 会省掉，不算改正；主机名里的 % 内核不认
    final uri = Uri.tryParse(url);
    final asWritten = uri != null && (uri.toString() == url || uri.toString() == url.replaceFirst(':443', ''));
    final validHost = asWritten && uri.isScheme('https') && uri.host.isNotEmpty && !uri.host.contains('%');
    if (!validHost || uri.port < 1 || uri.port > 65535) return (tag) async => const NodeDelayUnknown();
  }
  return (tag) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 2)
      // 环境变量里的代理（http_proxy）不用在本机接口上
      ..findProxy = (_) => 'DIRECT';
    try {
      final uri = Uri(
        scheme: 'http',
        host: '127.0.0.1',
        port: port,
        pathSegments: ['proxies', tag, 'delay'],
        queryParameters: {'timeout': '${timeout.inMilliseconds}', if (url.isNotEmpty) 'url': url},
      );
      final request = await client.getUrl(uri);
      final HttpClientResponse response;
      try {
        response = await request.close().timeout(timeout + grace);
      } on TimeoutException {
        return const NodeDelayFailed();
      }
      final body = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 3));
      switch (response.statusCode) {
        case HttpStatus.serviceUnavailable || HttpStatus.gatewayTimeout:
          return const NodeDelayFailed();
        case HttpStatus.ok:
          final delay = (jsonDecode(body) as Map<String, dynamic>)['delay'];
          return delay is int && delay > 0 ? NodeDelayOk(delay) : const NodeDelayUnknown();
        default:
          return const NodeDelayUnknown();
      }
    } catch (_) {
      return const NodeDelayUnknown();
    } finally {
      client.close(force: true);
    }
  };
}
