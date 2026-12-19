import 'dart:convert';

import 'package:clash_sing_app/src/utils/singbox_gen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_sing_box/flutter_sing_box.dart';

/// App 默认规则：插件配置模板里的 `route.rules`。Clash 订阅、节点链接的订阅导入时用它。
Future<List<Rule>> appDefaultRules() async {
  if (loadedDefaultRules case final rules?) return rules;
  final template = jsonDecode(await rootBundle.loadString(FlutterSingBoxConstants.templateConfig, cache: false));
  return loadedDefaultRules = SingBox.fromJson(template as Map<String, dynamic>).route.rules ?? const [];
}

/// [appDefaultRules] 读过一次以后的结果，没读过是 null。
List<Rule>? loadedDefaultRules;

/// 配置里的规则 [rules] 是不是 App 默认规则 [template]。
///
/// 不比顺序：不同版本的插件模板里顺序不一样，以前导入的配置留着当时的顺序。
/// 走代理的规则不比组名：导入时会换成订阅的默认组。
bool areAppDefaultRules(List<Rule> rules, List<Rule> template) {
  if (template.isEmpty || rules.length != template.length) return false;
  return listEquals(rules.map(_signature).toList()..sort(), template.map(_signature).toList()..sort());
}

String _signature(Rule rule) => jsonEncode({
  ...rule.toJson(),
  if (rule.outbound != null) 'outbound': rule.outbound == OutboundType.direct ? OutboundType.direct : '',
});
