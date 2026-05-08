import 'dart:convert';

import 'package:clash_sing_app/src/common/rule_definition.dart';
import 'package:clash_sing_app/src/constants/append_rule_target.dart';
import 'package:clash_sing_app/src/storage/in_memory_storage.dart';
import 'package:clash_sing_app/src/storage/key_value_storage.dart';
import 'package:clash_sing_app/src/storage/mmkv_storage.dart';
import 'package:flutter/material.dart';

import '../data/models/append_rule.dart';

class AppendRuleStorage {
  AppendRuleStorage._();
  static final _instance = AppendRuleStorage._();
  static AppendRuleStorage get instance => _instance;
  factory AppendRuleStorage() => _instance;

  /// 仅用于单元测试, 用 [InMemoryStorage] 代替默认的 [MmkvStorage]
  static void mockInit() => _storage = InMemoryStorage();

  static KeyValueStorage? _storage;
  static KeyValueStorage get storage => _storage ??= MmkvStorage('append-rule');

  int _increaseRuleIndex() {
    int index = storage.getInt(_Keys.ruleIndex);
    storage.setInt(_Keys.ruleIndex, ++index);
    return index;
  }

  List<int> allIndices() {
    return storage.allKeys
        .where((element) => element.startsWith(_Keys.appendRulePrefix))
        .map((element) => int.parse(element.replaceFirst(_Keys.appendRulePrefix, '')))
        .toList();
  }

  List<AppendRule> allRules() {
    return allIndices().map((index) => getRule(index)!).toList();
  }

  AppendRule? getRule(int index) {
    final jsonString = storage.getString('${_Keys.appendRulePrefix}$index');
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
    storage.setString('${_Keys.appendRulePrefix}${rule.index}', jsonEncode(rule.toJson()));
    return rule;
  }

  void delete(List<int> indices) {
    final keys = indices.map((index) => '${_Keys.appendRulePrefix}$index').toList();
    storage.removeValues(keys);
  }
}

class _Keys {
  static const String ruleIndex = "rule_index";
  static const String appendRulePrefix = "append_rule_";
}
