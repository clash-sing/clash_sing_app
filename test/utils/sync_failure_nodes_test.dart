import 'dart:convert';

import 'package:clash_sing_app/generated/app_localizations.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:clash_sing_app/src/utils/sync_failure.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

/// 订阅里有内核不认的节点时，整份导不进的两种情况：走真实的解析器。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // 内核不认的 shadowsocks 加密方式
  const badCipher = 'chacha20-poly1305';
  String clash(List<String> proxies) => [
    'proxies:',
    for (final p in proxies) '  - $p',
    'proxy-groups:',
    '  - {name: 节点选择, type: select, proxies: [${proxies.map((p) => RegExp(r'name: ([^,]+)').firstMatch(p)!.group(1)).join(', ')}]}',
    'rules:',
    '  - MATCH,节点选择',
  ].join('\n');
  String ss(String name, String cipher) =>
      '{name: $name, type: ss, server: example.com, port: 8388, cipher: $cipher, password: pw}';
  Map<String, dynamic> node(String tag, String method) =>
      {'type': 'shadowsocks', 'tag': tag, 'server': 'example.com', 'server_port': 8388, 'method': method, 'password': 'pw'};

  Future<Object> failureOf(String body) async {
    try {
      await SingBoxConfigProvider.provide(body);
    } catch (e) {
      return e;
    }
    fail('这段内容不该导入成功：$body');
  }

  final zh = lookupS(const Locale('zh'));

  /// 原生订阅：插件自带的完整模板换上给定的出站（插件只在配置模型读得进时跳过节点）。
  Future<String> native(List<Map<String, dynamic>> outbounds, {String? routeFinal, bool keepRules = true}) async {
    final template = jsonDecode(
      await rootBundle.loadString('packages/flutter_sing_box/assets/configs/singbox_config_template.json'),
    ) as Map<String, dynamic>;
    template['outbounds'] = outbounds;
    final route = template['route'] as Map<String, dynamic>;
    if (routeFinal != null) route['final'] = routeFinal;
    if (!keepRules) {
      route.remove('final');
      route['rules'] = [];
    }
    return jsonEncode(template);
  }

  test('节点都能用、只是没有 select 分组：插件补一个手动选择的组，导得进', () async {
    final config = await SingBoxConfigProvider.provide([
      'proxies:',
      '  - ${ss('node-a', 'aes-128-gcm')}',
      '  - ${ss('node-b', 'aes-128-gcm')}',
      'proxy-groups:',
      '  - {name: auto, type: url-test, proxies: [node-a, node-b], url: http://example.com, interval: 300}',
    ].join('\n'));
    final selectors = config.outbounds.where((o) => o.type == OutboundType.selector);
    expect(selectors, isNotEmpty);
  });

  test('Clash 订阅的节点全部不能用：插件明确报错，写「没有能用的节点」', () async {
    final e = await failureOf(clash([ss('node-a', badCipher), ss('node-b', badCipher)]));
    expect(classifySyncFailure(e), SyncFailure.noUsableNodes, reason: '$e');
  });

  test('原生订阅的节点全部不能用：插件明确报错，写「没有能用的节点」', () async {
    final e = await failureOf(await native([
      {'type': 'direct', 'tag': 'direct'},
      node('node-a', badCipher),
    ], keepRules: false));
    expect(classifySyncFailure(e), SyncFailure.noUsableNodes, reason: '$e');
  });

  test('原生订阅的坏节点被 route.final 直接用到：写出节点名', () async {
    final e = await failureOf(await native([
      {'type': 'selector', 'tag': 'proxy', 'outbounds': ['node-good', 'node-bad']},
      node('node-good', 'aes-256-gcm'),
      node('node-bad', badCipher),
      {'type': 'direct', 'tag': 'direct'},
    ], routeFinal: 'node-bad'));
    expect(classifySyncFailure(e), SyncFailure.nodesRejected, reason: '$e');
    expect(rejectedNodesOf(e), ['node-bad']);
    expect(saveFailedText(zh, SyncFailure.nodesRejected, nodes: rejectedNodesOf(e)), '保存失败：节点 node-bad 配置有错或不支持，请联系服务商');
    // 本地文件没有服务商可找
    expect(
      saveFailedText(zh, SyncFailure.nodesRejected, nodes: rejectedNodesOf(e), localFile: true),
      '保存失败：节点 node-bad 配置有错或不支持',
    );
    expect(syncFailedText(zh, SyncFailure.nodesRejected, nodes: rejectedNodesOf(e)), '更新失败：节点 node-bad 配置有错或不支持');
  });

  test('节点名多于两个时只写前两个和总数', () {
    final e = Exception('Invalid nodes cannot be skipped: route.final references a: x (skipped: a (shadowsocks): x; b (vmess): y; c (vless): z)');
    expect(rejectedNodesOf(e), ['a', 'b', 'c']);
    expect(syncFailureLabel(zh, SyncFailure.nodesRejected, nodes: rejectedNodesOf(e)), '节点 a、b 等 3 个配置有错或不支持');
  });

  test('节点的原因里带着「no usable proxy outbound left」：仍按真正的原因分类', () {
    // 原因里的值来自订阅（例如 uuid），只认插件写在前缀后面的那一句
    final e = Exception('Invalid nodes cannot be skipped: route.final references node-a: invalid uuid: no usable proxy outbound left '
        '(skipped: node-a (vless): invalid uuid: no usable proxy outbound left)');
    expect(classifySyncFailure(e), SyncFailure.nodesRejected, reason: '$e');
  });

  test('认不出节点名时写不带名字的一句', () {
    expect(syncFailureLabel(zh, SyncFailure.nodesRejected), '部分节点配置有错');
  });

  test('显示名为空的节点：写不带名字的一句，不写空名字，也不少算个数', () {
    // 两个区域指示符拼成一面显示时不画的旗：T + W
    const hiddenFlag = '\u{1F1F9}\u{1F1FC}';
    const unnamed = '部分节点配置有错';
    // 全部为空：只有不画的旗 / 只有空白
    expect(syncFailureLabel(zh, SyncFailure.nodesRejected, nodes: [hiddenFlag]), unnamed);
    expect(syncFailureLabel(zh, SyncFailure.nodesRejected, nodes: ['  ']), unnamed);
    // 部分为空
    expect(syncFailureLabel(zh, SyncFailure.nodesRejected, nodes: ['node-a', hiddenFlag]), unnamed);
    expect(syncFailureLabel(zh, SyncFailure.nodesRejected, nodes: ['node-a', 'node-b', ' ']), unnamed);
    // 全部非空：照常写名字
    expect(syncFailureLabel(zh, SyncFailure.nodesRejected, nodes: ['$hiddenFlag node-a']), '节点 node-a 配置有错或不支持');
  });

  test('节点名带换行：仍认得出这一项，名字个数和插件列出的一样', () {
    // 换行在末项
    final last = Exception(
      'Invalid nodes cannot be skipped: route.final references node-a: x '
      '(skipped: node-a (shadowsocks): unknown method: x; node-\nb (tuic): invalid uuid: y)',
    );
    expect(rejectedNodesOf(last), ['node-a', 'node-\nb']);
    // 换行在首项
    final first = Exception(
      'Invalid nodes cannot be skipped: route.final references node-a: x '
      '(skipped: node-\na (shadowsocks): unknown method: x; node-b (tuic): invalid uuid: y)',
    );
    expect(rejectedNodesOf(first), ['node-\na', 'node-b']);
    // 唯一一项
    final only = Exception(
      'Invalid nodes cannot be skipped: route.final references node-a: x '
      '(skipped: node-\na (shadowsocks): unknown method: x)',
    );
    expect(rejectedNodesOf(only), ['node-\na']);
  });

  test('类型带大写字母或点号：认得出每一项，名字个数和插件列出的一样', () {
    // 插件按出站的 type 原样写进括号，未建模的类型可以带大写字母和点号
    final mixed = Exception(
      'Invalid nodes cannot be skipped: route.final references node-b: unknown uTLS fingerprint: invalid '
      '(skipped: node-a (shadowsocks): unknown method: x; node-b (custom.v1): unknown uTLS fingerprint: invalid)',
    );
    expect(rejectedNodesOf(mixed), ['node-a', 'node-b']);
    // 已建模的小写类型、含大写和点号的类型、经前置节点被跳过的一项（原因里带另一个节点名）
    final withDetour = Exception(
      'Invalid nodes cannot be skipped: route.final references node-c: detour outbound skipped: node-b '
      '(skipped: node-a (hysteria2): invalid: x; node-b (Custom.V2): unknown uTLS fingerprint: invalid; '
      'node-c (shadowsocks): detour outbound skipped: node-b)',
    );
    expect(rejectedNodesOf(withDetour), ['node-a', 'node-b', 'node-c']);
  });

  test('有一项认不出：不写其中一部分名字，写不带名字的一句', () {
    // 原始 tag 为空串的一项写成 ` (vless): …`，认不出名字
    final partly = Exception(
      'Invalid nodes cannot be skipped: route.final references node-b: x '
      '(skipped: node-a (shadowsocks): unknown method: x; node-b (Custom.V2): unknown uTLS fingerprint: invalid; '
      ' (vless): invalid uuid)',
    );
    expect(rejectedNodesOf(partly), isEmpty);
    expect(
      syncFailureLabel(zh, SyncFailure.nodesRejected, nodes: rejectedNodesOf(partly)),
      '部分节点配置有错',
    );
    // 全部认不出
    final none = Exception('Invalid nodes cannot be skipped: route.final references x: y (skipped:  (vless): invalid uuid)');
    expect(rejectedNodesOf(none), isEmpty);
  });

  test('这两类的下一步是「重试」：链接没错，要等订阅改好', () {
    expect(syncFailureActionFor(SyncFailure.noUsableNodes), SyncFailureAction.retry);
    expect(syncFailureActionFor(SyncFailure.nodesRejected), SyncFailureAction.retry);
    expect(syncFailureLabel(zh, SyncFailure.noUsableNodes), '订阅里没有能用的节点');
  });
}
