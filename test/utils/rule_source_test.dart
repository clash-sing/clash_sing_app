import 'dart:convert';
import 'dart:io';

import 'package:clash_sing_app/src/utils/rule_source.dart';
import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_path_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    CoreStorage.mockInit();
    dir = await Directory.systemTemp.createTemp('rule_source_test');
    mockPathProviderChannel(dir.path);
  });
  tearDown(() => dir.delete(recursive: true));

  /// 用插件真的导入一份订阅，返回配置里的规则。
  Future<List<Rule>> import(String name, String content) async {
    final file = await File('${dir.path}/$name').writeAsString(content);
    final result = await ProfileService().fetchAndParse(link: file.uri);
    return result.singBox.route.rules ?? const [];
  }

  const clash = '''
proxies:
  - {name: node-a, type: ss, server: 192.0.2.1, port: 443, cipher: aes-128-gcm, password: example}
proxy-groups:
  - {name: 选择, type: select, proxies: [node-a]}
''';

  test('Clash 订阅的规则不会用上，配置里是 App 默认规则；订阅写没写规则都一样', () async {
    final template = await appDefaultRules();
    expect(template, isNotEmpty);
    for (final rules in ['', 'rules:\n  - DOMAIN,sub.example.com,DIRECT\n  - MATCH,选择\n']) {
      expect(areAppDefaultRules(await import('a.yaml', '$clash$rules'), template), isTrue, reason: rules);
    }
  });

  test('Base64 节点链接的订阅没有规则，配置里是 App 默认规则', () async {
    final rules = await import(
      'a.txt',
      base64.encode(utf8.encode('trojan://example@192.0.2.1:443?sni=example.com#node-a')),
    );
    expect(areAppDefaultRules(rules, await appDefaultRules()), isTrue);
  });

  test('模板里规则的顺序在不同插件版本里不一样：以前导入的也认得', () async {
    final template = await appDefaultRules();
    final private = template.firstWhere((rule) => rule.ipIsPrivate != null);
    final older = [...template.where((rule) => rule != private)]
      ..insert(template.lastIndexWhere((rule) => rule.clashMode != null), private);
    expect(older, isNot(template));
    expect(areAppDefaultRules(older, template), isTrue);
  });

  test('sing-box 订阅带着自己的规则：不是 App 默认规则', () async {
    final rules = await import(
      'a.json',
      '{"dns":{},"inbounds":[],"outbounds":[{"type":"direct","tag":"direct"},'
          '{"type":"trojan","tag":"node-a","server":"192.0.2.1","server_port":443,"password":"example"}],'
          '"route":{"rules":[{"action":"sniff"},{"domain":["sub.example.com"],"outbound":"direct"}]}}',
    );
    final template = await appDefaultRules();
    expect(rules, isNotEmpty);
    expect(areAppDefaultRules(rules, template), isFalse);
    expect(areAppDefaultRules(const [], template), isFalse);
  });

  test('规则条数和模板一样，但有一条的匹配条件或去向不同：不是 App 默认规则', () async {
    final template = await appDefaultRules();
    final index = template.indexWhere(
      (rule) => rule.domainSuffix != null && rule.outbound != null && rule.outbound != OutboundType.direct,
    );
    expect(index, isNonNegative);
    // 换掉这一条的几个字段；新建规则，不改模板里的对象
    List<Rule> changed(Map<String, dynamic> fields) =>
        [...template]..[index] = Rule.fromJson({...template[index].toJson(), ...fields});

    final otherMatch = changed({
      'domain_suffix': ['sub.example.com'],
    });
    expect(areAppDefaultRules(otherMatch, template), isFalse, reason: '匹配条件不同');
    final otherTarget = changed({'outbound': OutboundType.direct});
    expect(areAppDefaultRules(otherTarget, template), isFalse, reason: '走代理改成直连');
  });
}
