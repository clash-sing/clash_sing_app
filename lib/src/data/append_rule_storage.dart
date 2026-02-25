import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:mmkv/mmkv.dart';

import 'models/append_rule.dart';

class AppendRuleStorage {
  AppendRuleStorage._();

  static final instance = AppendRuleStorage._();

  factory AppendRuleStorage() => instance;

  MMKV? _mmkv;

  MMKV get mmkv {
    _mmkv ??= MMKV("appended-rules");
    return _mmkv!;
  }

  List<AppendRule> get rules {
    final jsonString = mmkv.decodeString(_Keys.rules);
    if (jsonString == null || jsonString.isEmpty) {
      return [];
    }
    try {
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList
          .whereType<Map<String, dynamic>>()
          .map((item) => AppendRule.fromJson(item))
          .toList();
    } catch (e) {
      debugPrint('解析 MMKV 数据失败：$e');
      return [];
    }
  }

  void save(AppendRule rule) {
    final rules = this.rules;
    rules.insert(0, rule);
    saveAll(rules);
  }

  void saveAll(List<AppendRule> rules) {
    final jsonString = jsonEncode(rules.map((e) => e.toJson()).toList());
    mmkv.encodeString(_Keys.rules, jsonString);
  }


}

class _Keys {
  static const String rules = "rules";
}
