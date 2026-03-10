import 'dart:convert';

import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:flutter/material.dart';
import 'package:mmkv/mmkv.dart';

import 'models/append_rule.dart';

class AppendRuleStorage {
  AppendRuleStorage._();

  static final instance = AppendRuleStorage._();

  factory AppendRuleStorage() => instance;

  MMKV? _mmkv;

  MMKV get mmkv {
    _mmkv ??= MMKV("append-rule");
    return _mmkv!;
  }

  int _increaseRuleIndex() {
    int index = mmkv.decodeInt(_Keys.ruleIndex);
    mmkv.encodeInt(_Keys.ruleIndex, ++index);
    return index;
  }

  List<int> allIndices() {
    return mmkv.allKeys
        .where((element) => element.startsWith(_Keys.appendRulePrefix))
        .map((element) => int.parse(element.replaceFirst(_Keys.appendRulePrefix, '')))
        .toList();
  }

  List<AppendRule> allRules() {
    return allIndices().map((index) => getRule(index)!).toList();
  }

  AppendRule? getRule(int index) {
    final jsonString = mmkv.decodeString('${_Keys.appendRulePrefix}$index');
    if (jsonString == null || jsonString.isEmpty) {
      return null;
    }
    try {
      final Map<String, dynamic> json = jsonDecode(jsonString);
      return AppendRule.fromJson(json);
    } catch (e) {
      debugPrint('解析 MMKV 数据失败：$e');
      return null;
    }
  }

  AppendRule save({
    required AppendRuleTarget target,
    required RuleConfig config,
    required dynamic value,
  }) {
    final AppendRule rule = AppendRule(
      index: _increaseRuleIndex(),
      name: config.name,
      value: value,
      target: target,
    );
    mmkv.encodeString('${_Keys.appendRulePrefix}${rule.index}', jsonEncode(rule.toJson()));
    return rule;
  }

  void delete(List<int> indices) {
    final keys = indices.map((index) => '${_Keys.appendRulePrefix}$index').toList();
    mmkv.removeValues(keys);
  }
}

class _Keys {
  static const String ruleIndex = "rule_index";
  static const String appendRulePrefix = "append_rule_";
}
