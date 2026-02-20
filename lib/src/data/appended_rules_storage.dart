import 'dart:convert';

import 'package:clash_sing_app/src/constants/app_constants.dart';
import 'package:flutter/material.dart';
import 'package:mmkv/mmkv.dart';

import 'models/appended_rule.dart';

class AppendedRulesStorage {
  AppendedRulesStorage._();

  static final instance = AppendedRulesStorage._();

  factory AppendedRulesStorage() => instance;

  MMKV? _mmkv;

  MMKV get mmkv {
    _mmkv ??= MMKV("appended-rules");
    return _mmkv!;
  }

  List<AppendedRule> get rules {
    final jsonString = mmkv.decodeString(_Keys.rules);
    if (jsonString == null || jsonString.isEmpty) {
      return [];
    }
    try {
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList
          .whereType<Map<String, dynamic>>()
          .map((item) => AppendedRule.fromJson(item))
          .toList();
    } catch (e) {
      debugPrint('解析 MMKV 数据失败：$e');
      return [];
    }
  }

  void saveAppendedRules(List<AppendedRule> rules) {
    final jsonString = jsonEncode(rules.map((e) => e.toJson()).toList());
    mmkv.encodeString(_Keys.rules, jsonString);
  }


}

class _Keys {
  static const String rules = "rules";
}
